# vLLM 启动与管理脚本

用于在服务器上快速启动和管理 vLLM 服务的脚本集合。

## 脚本说明

- `start_vllm.sh` - vLLM 启动脚本（支持多种运行方案）
- `manage_vllm.sh` - vLLM 管理脚本（状态/日志/停止/重启/测试）
- `restart_vllm.sh` - 一键重启 vLLM
- `test_vllm.py` - API 测试脚本
- `quick_test.py` - 快速测试

## 使用方法

```bash
# 启动 vLLM（默认方案 C）
bash start_vllm.sh C

# 查看状态
bash manage_vllm.sh status

# 停止服务
bash manage_vllm.sh stop
```
