import requests
import json

# vLLM 服务配置
VLLM_HOST = "http://192.168.0.218:8000"
MODEL_NAME = "./models/cyankiwi/Qwen3.5-9B-AWQ-4bit"

def test_vllm_connection():
    print("=" * 60)
    print(f"正在测试 vLLM 服务: {VLLM_HOST}")
    print(f"模型: {MODEL_NAME}")
    print("=" * 60)

    # 1. 测试基本连通性 - 健康检查
    print("\n[1/4] 测试基本连通性 (健康检查)...")
    try:
        resp = requests.get(f"{VLLM_HOST}/health", timeout=5)
        print(f"  ✅ 健康检查通过! 状态码: {resp.status_code}")
        if resp.text:
            print(f"  响应内容: {resp.text}")
        else:
            print(f"  响应内容: (空，服务正常)")
    except requests.exceptions.ConnectionError:
        print(f"  ❌ 连接失败! 无法连接到 {VLLM_HOST}")
        print("  请确认:")
        print("    - vLLM 服务是否已启动")
        print("    - 端口是否正确 (默认 8000)")
        print("    - 防火墙是否放行")
        return False
    except requests.exceptions.Timeout:
        print(f"  ❌ 连接超时! 服务响应过慢")
        return False

    # 2. 获取模型信息
    print("\n[2/4] 获取模型信息...")
    try:
        resp = requests.get(f"{VLLM_HOST}/v1/models", timeout=10)
        if resp.status_code == 200:
            models_info = resp.json()
            print(f"  ✅ 获取模型列表成功!")
            print(f"  模型信息: {json.dumps(models_info, indent=4, ensure_ascii=False)}")
        else:
            print(f"  ⚠️ 获取模型列表返回状态码: {resp.status_code}")
    except Exception as e:
        print(f"  ⚠️ 获取模型信息失败: {e}")

    # 3. 测试聊天补全接口 (Chat Completions API)
    print("\n[3/4] 测试 Chat Completions API...")
    try:
        chat_payload = {
            "model": MODEL_NAME,
            "messages": [
                {"role": "user", "content": "你好，请用一句话介绍你自己。"}
            ],
            "max_tokens": 512,   # Qwen3.5 有 reasoning 内容，需要足够空间
            "temperature": 0.7,
        }
        resp = requests.post(
            f"{VLLM_HOST}/v1/chat/completions",
            json=chat_payload,
            timeout=120,
        )
        if resp.status_code == 200:
            result = resp.json()
            choice = result["choices"][0]
            message = choice["message"]
            print(f"  ✅ Chat Completions API 调用成功!")
            print(f"  finish_reason: {choice['finish_reason']}")
            # Qwen3.5 可能返回 content (最终回复) 和 reasoning (思维链)
            if message.get("content"):
                print(f"  模型回复: {message['content'].strip()}")
            if message.get("reasoning"):
                print(f"  思维链(reasoning): {message['reasoning'][:200]}...")
            usage = result.get("usage", {})
            print(f"  Token 用量: prompt={usage.get('prompt_tokens')}, completion={usage.get('completion_tokens')}, total={usage.get('total_tokens')}")
        else:
            print(f"  ⚠️ Chat Completions 返回状态码: {resp.status_code}")
            print(f"  响应内容: {resp.text[:500]}")
    except Exception as e:
        print(f"  ⚠️ Chat Completions 测试失败: {e}")

    # 4. 测试文本补全接口 (Completions API)
    print("\n[4/4] 测试 Completions API...")
    try:
        completion_payload = {
            "model": MODEL_NAME,
            "prompt": "人工智能是",
            "max_tokens": 100,
            "temperature": 0.7,
        }
        resp = requests.post(
            f"{VLLM_HOST}/v1/completions",
            json=completion_payload,
            timeout=60,
        )
        if resp.status_code == 200:
            result = resp.json()
            print(f"  ✅ Completions API 调用成功!")
            text = result["choices"][0]["text"]
            print(f"  补全结果: {text.strip()}")
        else:
            print(f"  ⚠️ Completions 返回状态码: {resp.status_code}")
            print(f"  响应内容: {resp.text[:500]}")
    except Exception as e:
        print(f"  ⚠️ Completions 测试失败: {e}")

    print("\n" + "=" * 60)
    print("✅ 所有测试完成!")
    print("=" * 60)
    return True


if __name__ == "__main__":
    test_vllm_connection()
