# BabyGo · 小成长星

儿童成长激励打卡 App（Flutter + FastAPI + Vue 管理后台）

## 目录

- `BabyGo-front`：Flutter 客户端
- `BabyGo-backend`：FastAPI 后端 + Docker（MySQL/Redis）
- `BabyGo-admin`：Vue 管理后台
- `scripts`：一键启停 / 打包脚本

## 快速启动（Windows）

```powershell
.\scripts\start-all.ps1
```

- 后端：http://localhost:8000/docs
- 管理后台：http://localhost:3000
- Flutter Web：http://localhost:5001

复制 `BabyGo-backend/.env.example` 为 `.env` 并按需修改。

## 测试账号

| 角色 | 手机号 | 密码 |
|------|--------|------|
| 家长 | 18988888888 | 123456 |
| 管理员 | 18900000000 | 123456 |

## 说明

本地密钥、`node_modules`、`venv`、构建产物不会提交到仓库。
