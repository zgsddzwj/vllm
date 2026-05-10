#!/bin/bash
# ============================================================
#  vLLM 管理脚本 - Qwen3.5-9B-AWQ-4bit
#  用法: bash manage_vllm.sh <命令>
#    status   - 查看服务状态和显存使用
#    logs     - 查看实时日志 (支持 tail 参数)
#    stop     - 停止 vLLM 服务
#    restart  - 重启 vLLM 服务 (默认用方案C)
#    test     - 快速测试 API 是否正常
#    info     - 显示完整配置信息
# ============================================================

LOG_DIR="./vllm_logs"
PID_FILE="${LOG_DIR}/vllm.pid"
PORT=8000

# ======================== 颜色定义 ========================
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

COMMAND="${1:-help}"

case "${COMMAND}" in
    status)
        echo ""
        echo -e "${CYAN}============================================================${NC}"
        echo -e "${CYAN}  vLLM 服务状态${NC}"
        echo -e "${CYAN}============================================================${NC}"
        echo ""

        # 检查进程
        if [ -f "${PID_FILE}" ]; then
            PID=$(cat "${PID_FILE}")
            if ps -p "${PID}" > /dev/null 2>&1; then
                echo -e "  ${GREEN}✅ vLLM 进程运行中${NC}  PID: ${PID}"
                echo -e "  运行时间: $(ps -o etime= -p "${PID}" 2>/dev/null | tr -d ' ')"
            else
                echo -e "  ${RED}❌ PID 文件存在但进程已死${NC}  (残留 PID: ${PID})"
                PID=""
            fi
        else
            echo -e "  ${YELLOW}⚠️  未找到 PID 文件，服务可能未通过脚本启动${NC}"

            # 尝试查找 vLLM 进程
            FOUND_PID=$(pg -f "vllm serve" 2>/dev/null || pgrep -f "vllm serve" 2>/dev/null || echo "")
            if [ -n "${FOUND_PID}" ]; then
                echo -e "  ${YELLOW}🔍 发现 vLLM 进程: ${FOUND_PID}${NC}"
                PID="${FOUND_PID}"
            fi
        fi

        echo ""

        # 检查 HTTP 健康状态
        HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" -m 5 "http://localhost:${PORT}/health" 2>/dev/null || echo "000")
        if [ "${HTTP_CODE}" = "200" ]; then
            echo -e "  ${GREEN}✅ API 服务正常${NC}   http://localhost:${PORT} (HTTP ${HTTP_CODE})"
        else
            echo -e "  ${RED}❌ API 无响应${NC}   http://localhost:${PORT} (HTTP ${HTTP_CODE})"
        fi

        echo ""

        # GPU 信息
        echo -e "  ${BLUE}💾 GPU 显存状态:${NC}"
        nvidia-smi --query-gpu=index,name,utilization.gpu,memory.used,memory.total,memory.free,temperature.gpu \
            --format=csv,noheader 2>/dev/null | while IFS=',' read -r idx name util used total free temp; do
            used_gb=$(echo "${used}" | tr -d ' ')
            total_gb=$(echo "${total}" | tr -d ' ')
            free_gb=$(echo "${free}" | tr -d ' ')
            usage_pct=$(awk "BEGIN {printf \"%.1f\", (${used_gb%% *} / ${total_gb%% *}) * 100}")
            color="${GREEN}"
            if [ "$(echo "${usage_pct} > 90" | bc -l 2>/dev/null)" = "1" ]; then
                color="${RED}"
            elif [ "$(echo "${usage_pct} > 70" | bc -l 2>/dev/null)" = "1" ]; then
                color="${YELLOW}"
            fi
            echo -e "    GPU[${idx}] ${name} | 显存: ${color}${used_gb}/${total_gb} GB (${usage_pct}%)${NC} | 温度: ${temp}°C | 利用率: ${util}"
        done 2>/dev/null || echo "    (无法获取 GPU 信息，请检查 nvidia-smi)"

        echo ""

        # 模型信息
        MODEL_INFO=$(curl -s -m 5 "http://localhost:${PORT}/v1/models" 2>/dev/null | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    for m in data.get('data', []):
        print(f\"模型: {m['id']}\")
        print(f\"最大上下文: {m.get('max_model_len', 'N/A')} tokens\")
except:
    print('无法获取模型信息')
" 2>/dev/null)
        if [ -n "${MODEL_INFO}" ]; then
            echo -e "  ${BLUE}📦 模型信息:${NC}"
            echo "${MODEL_INFO}" | while read -r line; do
                echo "    ${line}"
            done
        fi

        echo ""
        ;;

    logs)
        LINES="${2:-100}"
        echo -e "${CYAN}📋 vLLM 最近 ${LINES} 行日志 (实时跟踪中, Ctrl+C 退出):${NC}"
        echo ""

        # 找到最新的日志文件
        LATEST_LOG=$(ls -t "${LOG_DIR}"/vllm_*.log 2>/dev/null | head -1)

        if [ -z "${LATEST_LOG}" ]; then
            echo -e "${RED}❌ 未找到日志文件${NC}"
            exit 1
        fi

        echo -e "  📄 日志文件: ${LATEST_LOG}"
        echo -e "${YELLOW}─────────────────────────────────────────────────${NC}"
        tail -f -n "${LINES}" "${LATEST_LOG}"
        ;;

    stop)
        echo ""
        echo -e "${CYAN}🛑 正在停止 vLLM 服务...${NC}"

        if [ -f "${PID_FILE}" ]; then
            PID=$(cat "${PID_FILE}")
            if ps -p "${PID}" > /dev/null 2>&1; then
                kill "${PID}"
                sleep 3

                # 强制杀死（如果还没死）
                if ps -p "${PID}" > /dev/null 2>&1; then
                    echo -e "  ${YELLOW}⚠️  正常停止失败，强制终止...${NC}"
                    kill -9 "${PID}"
                    sleep 1
                fi

                if ! ps -p "${PID}" > /dev/null 2>&1; then
                    echo -e "  ${GREEN}✅ vLLM 已停止${NC} (PID: ${PID})"
                else
                    echo -e "  ${RED}❌ 无法停止进程!${NC}"
                    exit 1
                fi
            else
                echo -e "  ${YELLOW}⚠️  进程已不存在${NC}"
            fi
            rm -f "${PID_FILE}"
        else
            # 尝试杀掉所有 vllm serve 进程
            PGREP=$(pgrep -f "vllm serve" 2>/dev/null || echo "")
            if [ -n "${PGREP}" ]; then
                echo -e "  🔍 发现 vLLM 进程: ${PGREP}，正在终止..."
                pkill -f "vllm serve" 2>/dev/null || true
                sleep 2
                pkill -9 -f "vllm serve" 2>/dev/null || true
                echo -e "  ${GREEN}✅ 已终止${NC}"
            else
                echo -e "  ${YELLOW}⚠️  没有找到运行中的 vLLM 进程${NC}"
            fi
        fi

        # 清理显存
        echo ""
        echo -e "${BLUE}💾 当前显存:${NC}"
        nvidia-smi --query-gpu=memory.used,memory.total,memory.free --format=csv,noheader,nounits 2>/dev/null || echo "    (无GPU信息)"
        echo ""
        ;;

    restart)
        echo ""
        echo -e "${CYAN}🔄 正在重启 vLLM 服务...${NC}"
        bash "${0}" stop
        sleep 2
        SCRIPT_DIR="$(cd "$(dirname "${0}")" && pwd)"
        bash "${SCRIPT_DIR}/start_vllm.sh" "${2:-C}"
        ;;

    test)
        echo ""
        echo -e "${CYAN}🧪 快速测试 vLLM API${NC}"
        echo -e "${CYAN}============================================================${NC}"
        echo ""

        # 获取模型名
        MODEL_NAME=$(curl -s -m 5 "http://localhost:${PORT}/v1/models" 2>/dev/null | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    print(data['data'][0]['id'])
except:
    print('')
" 2>/dev/null)

        if [ -z "${MODEL_NAME}" ]; then
            echo -e "  ${RED}❌ 无法连接到 vLLM 服务或获取模型名${NC}"
            exit 1
        fi

        echo -e "  📦 模型: ${MODEL_NAME}"
        echo -e "  🧪 发送测试请求... (可能需要 10-30 秒)"
        echo ""

        RESPONSE=$(curl -s -m 120 "http://localhost:${PORT}/v1/chat/completions" \
            -H "Content-Type: application/json" \
            -d "{\"model\": \"${MODEL_NAME}\", \"messages\": [{\"role\": \"user\", \"content\": \"你好，用一句话介绍你自己\"}], \"max_tokens\": 256, \"temperature\": 0.7}" 2>&1)

        # 解析响应
        CONTENT=$(echo "${RESPONSE}" | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    choice = data.get('choices', [{}])[0]
    msg = choice.get('message', {})
    content = msg.get('content', '')
    reasoning = msg.get('reasoning', '')
    finish = choice.get('finish_reason', '')
    usage = data.get('usage', {})
    print(f'FINISH:{finish}')
    if content:
        print(f'CONTENT:{content.strip()}')
    if reasoning:
        print(f'REASONING:{reasoning[:150]}...')
    print(f'TOKENS:prompt={usage.get(\"prompt_tokens\",\"?\")},completion={usage.get(\"completion_tokens\",\"?\")},total={usage.get(\"total_tokens\",\"?\")}')
except Exception as e:
    print(f'ERROR:{sys.stdin.read()[:300]}')
" 2>/dev/null)

        if echo "${CONTENT}" | grep -q "^ERROR:"; then
            echo -e "  ${RED}❌ 测试失败${NC}"
            echo "${CONTENT}" | sed 's/ERROR://'
        else
            echo -e "  ${GREEN}✅ 测试成功!${NC}"
            echo ""
            IFS='
'
            for line in ${CONTENT}; do
                case "${line}" in
                    FINISH:*)   echo -e "  完成原因: ${line#FINISH:}" ;;
                    CONTENT:*)  echo -e "  ${BLUE}模型回复:${NC} ${line#CONTENT:}" ;;
                    REASONING:*) echo -e "  ${YELLOW}思维链:${NC} ${line#REASONING:}" ;;
                    TOKENS:*)   echo -e "  Token用量: ${line#TOKENS:}" ;;
                esac
            done
        fi
        echo ""
        ;;

    info)
        echo ""
        echo -e "${CYAN}============================================================${NC}"
        echo -e "${CYAN}  vLLM 配置信息 & 使用指南${NC}"
        echo -e "${CYAN}============================================================${NC}"
        echo ""
        echo -e "  ${BLUE}📋 启动方案:${NC}"
        echo "    方案 A: 长上下文优先    bash start_vllm.sh A"
        echo "              → 8K tokens 上下文, ~4路并发"
        echo ""
        echo "    方案 B: 高并发优先      bash start_vllm.sh B"
        echo "              → 2K tokens 上下文, ~32路并发"
        echo ""
        echo "    方案 C: 均衡推荐 (默认)  bash start_vllm.sh C"
        echo "              → 4K tokens 上下文, ~16路并发 ⭐"
        echo ""
        echo -e "  ${BLUE}📋 管理命令:${NC}"
        echo "    bash manage_vllm.sh status   - 查看状态"
        echo "    bash manage_vllm.sh logs     - 查看日志"
        echo "    bash manage_vllm.sh logs 50  - 查看最近50行日志"
        echo "    bash manage_vllm.sh stop     - 停止服务"
        echo "    bash manage_vllm.sh restart  - 重启服务"
        echo "    bash manage_vllm.sh test     - 快速测试API"
        echo "    bash manage_vllm.sh info     - 显示本帮助"
        echo ""
        echo -e "  ${BLUE}📋 客户端调用示例:${NC}"
        IP=$(hostname -I | awk '{print $1}' 2>/dev/null || echo "<服务器IP>")
        cat <<EOF

    Python (OpenAI 兼容):
    ┌──────────────────────────────────────────────────┐
    │ from openai import OpenAI                         │
    │                                                  │
    │ client = OpenAI(                                  │
    │     base_url="http://${IP}:${PORT}/v1",           │
    │     api_key="token-abc123",                       │
    │ )                                                │
    │                                                  │
    │ resp = client.chat.completions.create(            │
    │     model="./models/cyankiwi/Qwen3.5-9B-AWQ-4bit",│
    │     messages=[{"role": "user",                   │
    │               "content": "你好"}],               │
    │     max_tokens=512,                               │
    │ )                                                │
    │ print(resp.choices[0].message.content)            │
    └──────────────────────────────────────────────────┘

    curl 命令:
    ┌──────────────────────────────────────────────────────────────┐
    │ curl http://${IP}:${PORT}/v1/chat/completions \\             │
    │   -H "Content-Type: application/json" \\                      │
    │   -d '{"model":"./models/cyankiwi/Qwen3.5-9B-AWQ-4bit",     │
    │       "messages":[{"role":"user","content":"你好"}],          │
    │       "max_tokens":512}'                                     │
    └──────────────────────────────────────────────────────────────┘
EOF
        echo ""
        echo -e "  ${BLUE}📋 关键优化参数说明:${NC}"
        echo "    --kv-cache-dtype fp8     KV Cache 用 FP8，省约50%显存"
        echo "    --gpu-memory-utilization 0.95  显存利用率设为95%"
        echo "    --enable-prefix-caching  缓存相同前缀，减少重复计算"
        echo "    --max-model-len          最大上下文长度 (影响KV Cache大小)"
        echo "    --max-num-seqs           最大并发序列数 (影响KV Cache大小)"
        echo ""
        ;;

    help|*)
        echo ""
        echo -e "${CYAN}vLLM 管理脚本 - Qwen3.5-9B-AWQ-4bit${NC}"
        echo ""
        echo "用法: bash manage_vllm.sh <命令> [参数]"
        echo ""
        echo "命令:"
        echo -e "  ${GREEN}status${NC}       查看服务状态、GPU显存、模型信息"
        echo -e "  ${GREEN}logs${NC} [行数]  查看实时日志 (默认100行)"
        echo -e "  ${GREEN}stop${NC}         停止 vLLM 服务"
        echo -e "  ${GREEN}restart${NC} [方案] 重启服务 (A/B/C, 默认C)"
        echo -e "  ${GREEN}test${NC}         快速测试 API 是否正常"
        echo -e "  ${GREEN}info${NC}         显示完整配置和使用指南"
        echo -e "  ${GREEN}help${NC}         显示此帮助信息"
        echo ""
        echo "示例:"
        echo "  bash manage_vllm.sh status"
        echo "  bash manage_vllm.sh logs 50"
        echo "  bash manage_vllm.sh restart A"
        echo "  bash manage_vllm.sh test"
        echo ""
        ;;
esac
