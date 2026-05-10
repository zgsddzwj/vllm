#!/bin/bash
# ============================================================
#  vLLM 启动脚本 - Qwen3.5-9B-AWQ-4bit (16GB 显存优化版)
#  服务器: 192.168.0.218
#  用法: bash start_vllm.sh [方案]
#    方案A: 长上下文优先 (8K)
#    方案B: 高并发优先   (32路并发)
#    方案C: 均衡推荐     (默认, 4K上下文/16路并发)
# ============================================================

set -e

# ======================== 配置区 ========================
MODEL_PATH="./models/cyankiwi/Qwen3.5-9B-AWQ-4bit"
HOST="0.0.0.0"
PORT=8000
API_KEY="token-abc123"
GPU_ID=0

# 日志目录
LOG_DIR="./vllm_logs"
mkdir -p "${LOG_DIR}"
LOG_FILE="${LOG_DIR}/vllm_$(date +%Y%m%d_%H%M%S).log"
PID_FILE="${LOG_DIR}/vllm.pid"

# ======================== 选择方案 ========================
CASE="${1:-C}"

echo "============================================================"
echo "  vLLM 启动配置 - Qwen3.5-9B-AWQ-4bit"
echo "  显存: 16GB | GPU: ${GPU_ID} | 模型: ${MODEL_PATH}"
echo "============================================================"

case "${CASE}" in
    A|a|long)
        echo ""
        echo "  📌 方案 A: 长上下文优先 (max_model_len=8192)"
        echo "     适用: 长文档处理、长对话场景"
        echo "     并发: ~4 路 | 上下文: 8K tokens"
        MAX_MODEL_LEN=8192
        MAX_NUM_SEQS=4
        MAX_BATCHED_TOKENS=8192
        ;;
    B|b|concurrent)
        echo ""
        echo "  📌 方案 B: 高并发优先 (max_num_seqs=32)"
        echo "     适用: 多人同时使用、高吞吐场景"
        echo "     并发: ~32 路 | 上下文: 2K tokens"
        MAX_MODEL_LEN=2048
        MAX_NUM_SEQS=32
        MAX_BATCHED_TOKENS=16384
        ;;
    C|c|balanced|*)
        echo ""
        echo "  📌 方案 C: 均衡推荐 (默认) ⭐"
        echo "     适用: 日常使用、开发测试"
        echo "     并发: ~16 路 | 上下文: 4K tokens"
        MAX_MODEL_LEN=4096
        MAX_NUM_SEQS=16
        MAX_BATCHED_TOKENS=8192
        ;;
esac

# ======================== 检查是否已运行 ========================
if [ -f "${PID_FILE}" ]; then
    PID=$(cat "${PID_FILE}")
    if ps -p "${PID}" > /dev/null 2>&1; then
        echo ""
        echo "  ⚠️  vLLM 已在运行! PID=${PID}"
        echo "  如需重启，请先执行: bash manage_vllm.sh stop"
        exit 1
    else
        echo "  🧹 清理残留 PID 文件"
        rm -f "${PID_FILE}"
    fi
fi

# ======================== 显示显存信息 ========================
echo ""
echo "  💾 GPU 显存信息:"
nvidia-smi --query-gpu=name,memory.total,memory.free,memory.used --format=csv,noheader,nounits 2>/dev/null || echo "    (无法获取 GPU 信息)"

echo ""
echo "  🚀 启动 vLLM 服务..."
echo "  📋 日志文件: ${LOG_FILE}"
echo ""

# ======================== 启动 vLLM ========================
CUDA_VISIBLE_DEVICES="${GPU_ID}" nohup vllm serve "${MODEL_PATH}" \
    --host "${HOST}" \
    --port "${PORT}" \
    --dtype auto \
    --api-key "${API_KEY}" \
    --max-model-len "${MAX_MODEL_LEN}" \
    --gpu-memory-utilization 0.95 \
    --kv-cache-dtype fp8 \
    --max-num-seqs "${MAX_NUM_SEQS}" \
    --max-num-batched-tokens "${MAX_BATCHED_TOKENS}" \
    --enable-prefix-caching \
    --trust-remote-code \
    > "${LOG_FILE}" 2>&1 &

VLLM_PID=$!
echo "${VLLM_PID}" > "${PID_FILE}"

echo "  ✅ vLLM 已启动! PID=${VLLM_PID}"
echo ""
echo "  ⏳ 等待服务就绪..."
echo ""

# 等待服务启动（最多等待 120 秒）
MAX_WAIT=120
WAITED=0
while [ ${WAITED} -lt ${MAX_WAIT} ]; do
    if curl -s -m 5 "http://localhost:${PORT}/health" > /dev/null 2>&1; then
        echo "  🎉 服务已就绪!"
        echo ""
        echo "  ┌─────────────────────────────────────────┐"
        echo "  │  API 地址: http://$(hostname -I | awk '{print $1}'):${PORT}         │"
        echo "  │  模型:     Qwen3.5-9B-AWQ-4bit          │"
        echo "  │  上下文:   ${MAX_MODEL_LEN} tokens                  │"
        echo "  │  最大并发: ${MAX_NUM_SEQS} 路                      │"
        echo "  │  KV Cache: FP8                            │"
        echo "  │  日志:     tail -f ${LOG_FILE} │"
        echo "  └─────────────────────────────────────────┘"
        echo ""
        echo "  🔧 管理命令:"
        echo "    查看状态: bash manage_vllm.sh status"
        echo "    查看日志: bash manage_vllm.sh logs"
        echo "    停止服务: bash manage_vllm.sh stop"
        echo "    重启服务: bash manage_vllm.sh restart"
        echo ""
        exit 0
    fi

    # 检查进程是否还活着
    if ! ps -p "${VLLM_PID}" > /dev/null 2>&1; then
        echo "  ❌ vLLM 进程异常退出!"
        echo "  📋 最后日志输出:"
        tail -30 "${LOG_FILE}" 2>/dev/null || echo "    (无日志)"
        rm -f "${PID_FILE}"
        exit 1
    fi

    sleep 3
    WAITED=$((WAITED + 3))
    printf "  ⏳  已等待 %ds...\r" "${WAITED}"
done

echo ""
echo "  ❌ 超时! 服务未在 ${MAX_WAIT}s 内启动"
echo "  📋 请检查日志: tail -100 ${LOG_FILE}"
exit 1
