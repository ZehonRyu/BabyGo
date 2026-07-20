import requests

BASE_URL = 'http://localhost:8000/api'

login_data = {'phone': '13800138001', 'password': '123456'}
login_response = requests.post(f'{BASE_URL}/user/login', json=login_data)
print(f'登录响应: {login_response.json()}')

token = login_response.json().get('access_token') or login_response.json().get('token')
print(f'Token: {token}')
headers = {'Authorization': f'Bearer {token}'}

children_response = requests.get(f'{BASE_URL}/child', headers=headers)
children_data = children_response.json()
print(f'儿童响应: {children_data}')

children = children_data if isinstance(children_data, list) else []
if children:
    child_id = children[0]['id']
    child_name = children[0]['name']
    child_score = children[0]['available_score']
    print(f'儿童: {child_name}, ID: {child_id}, 积分: {child_score}')
else:
    print('没有儿童')
    exit()

rewards_response = requests.get(f'{BASE_URL}/reward/config', headers=headers)
rewards_data = rewards_response.json()
rewards = rewards_data if isinstance(rewards_data, list) else []
print(f'奖励列表: {len(rewards)}个')
for r in rewards:
    print(f'  - {r["reward_name"]}: {r["required_score"]}积分')

if not rewards:
    print('\n创建奖励...')
    reward_data = {
        'reward_name': '看动画片',
        'required_score': 20,
        'description': '可以看30分钟动画片',
        'is_active': True
    }
    create_response = requests.post(f'{BASE_URL}/reward/config', json=reward_data, headers=headers)
    print(f'创建奖励结果: {create_response.status_code}')
    print(f'响应: {create_response.json()}')
    
    rewards_response = requests.get(f'{BASE_URL}/reward/config', headers=headers)
    rewards_data = rewards_response.json()
    rewards = rewards_data if isinstance(rewards_data, list) else []

if rewards:
    reward_id = rewards[0]['id']
    reward_name = rewards[0]['reward_name']
    print(f'\n兑换奖励: {reward_name}')
    exchange_data = {'child_id': child_id, 'reward_id': reward_id}
    exchange_response = requests.post(f'{BASE_URL}/reward/exchange', json=exchange_data, headers=headers)
    print(f'兑换结果: {exchange_response.status_code}')
    print(f'响应: {exchange_response.json()}')

exchanges_response = requests.get(f'{BASE_URL}/reward/exchange/list', headers=headers)
exchanges_data = exchanges_response.json()
exchanges = exchanges_data if isinstance(exchanges_data, list) else []
print(f'\n兑换记录: {len(exchanges)}条')
for e in exchanges:
    status_text = '待审批' if e['status'] == 1 else '已同意' if e['status'] == 2 else '已驳回'
    print(f'  - {e["reward_name"]}: 状态={status_text}')
