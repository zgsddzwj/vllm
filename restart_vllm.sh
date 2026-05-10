#!/bin/bash
# 一键重启 vLLM - 简单稳定版
# 用法: bash restart_vllm.sh

echo "=== 1. 清理旧进程 ==="
pkill -9 -f "vllm serve" 2>/dev/null
sleep 3
echo "✅ 已清理"

echo ""
echo "=== 2. 启动 vLLM (简单模式) ==="
cd /home/wangjian
nohup /home/wangjian/myenv/bin/vllm serve \
    /home/wangjian/workspace/ai_project/models/cyankiwi/Qwen3.5-9B-AWQ-4bit \
    --host 0.0.0.0 \
    --port 8000 \
    --api-key token-abc123 \
    --trust-remote-code \
    --enforce-eager \
    > /home/wangjian/vllm_logs/vllm_simple.log 2>&1 &

PID=$!
echo "✅ 启动中... PID=${PID}"
echo ""

echo "=== 3. 等待服务就绪 (最多2分钟) ==="
for i in $(seq 1 40); do
    if curl -s -m 3 http://localhost:8000/health > /dev/null 2>&1; then
        echo ""
        echo "🎉 服务已就绪!"
        echo "   API: http://$(hostname -I | awk '{print $1}'):8000"
        nvidia-smi --query-gpu=memory.used,memory.total,memory.free --format=csv,noheader
        exit 0
    fi
    if ! ps -p ${PID} > /dev/null 2>&1; then
        echo ""
        echo "❌ 进程退出了! 错误日志:"
        tail -30 /home/wangjian/vllm_logs/vllm_simple.log
        exit 1
    fi
    printf "   ⏳ %ds...\r" $((i*3))
    sleep 3
done

echo ""
echo "⚠️ 超时，请手动检查: tail -50 /home/wangjian/vllm_logs/vllm_simple.log"
