import requests, json

r = requests.post('http://192.168.0.218:8000/v1/chat/completions',
    headers={'Content-Type': 'application/json', 'Authorization': 'Bearer token-abc123'},
    json={'model': '/home/wangjian/workspace/ai_project/models/cyankiwi/Qwen3.5-9B-AWQ-4bit', 'messages': [{'role': 'user', 'content': '你好，用一句话介绍你自己'}], 'max_tokens': 256, 'temperature': 0.7},
    timeout=120)
d = r.json()
c = d['choices'][0]['message']
print(f'finish_reason: {d["choices"][0]["finish_reason"]}')
if c.get('content'): print(f"回复: {c['content'].strip()}")
if c.get('reasoning'): print(f"思维链: {c['reasoning'][:200]}...")
u = d.get('usage', {})
print(f'Tokens: prompt={u.get("prompt_tokens","?")}, completion={u.get("completion_tokens","?")}, total={u.get("total_tokens","?")}')
