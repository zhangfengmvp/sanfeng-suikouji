# 阿里云资源初始化指南

本项目使用阿里云作为云端后端。个人使用请求量很低，优先按量付费，避免开通高成本常驻资源。

## 需要用到的服务

- 函数计算 FC：承载 HTTP API。
- API 网关：统一 HTTPS 入口和鉴权。
- RDS MySQL：持久化账目、分类、设置和同步元信息。
- 百炼：模式 B 语音转写，以及两种模式共用的文本结构化解析。
- OSS：可选，用于模式 B 临时音频；第一版可不长期使用。

## 地域建议

选择一个离你较近的地域，例如 `cn-hangzhou`、`cn-shanghai` 或 `cn-shenzhen`。所有资源尽量放在同一地域，减少延迟和内网配置复杂度。

## 账号与权限

1. 注册阿里云账号并完成实名认证。
2. 建议创建 RAM 用户并授予最小权限，避免直接使用主账号 AccessKey。
3. AccessKey 只保存在服务端环境变量或密钥管理服务中，客户端不保存。

## RDS MySQL

1. 创建 MySQL 实例，规格选择最低可用配置即可。
2. 创建数据库，例如 `personal_ledger`。
3. 创建应用用户并授予该库的读写权限。
4. 执行 `server/migrations/` 下的 SQL 迁移脚本。
5. 建议白名单只允许你的函数计算 VPC 或临时调试 IP 访问。

## 函数计算 FC

1. 创建函数计算服务，例如 `personal-ledger`。
2. 创建 Node.js 函数，入口为 `server/dist/index.handler`。
3. 配置环境变量，参见下方表格。
4. 将函数接入 API 网关。

## API 网关

1. 创建 HTTP API，绑定函数计算。
2. 配置 HTTPS 域名或使用默认公网域名。
3. 配置简单鉴权：客户端请求头携带 `Authorization: Bearer <token>`。
4. 记录公网访问地址，填入 App 设置页的 API Base URL。

## 百炼

1. 开通百炼服务。
2. 确认可用模型、语音转写能力和额度。
3. 创建 API Key，仅保存在函数计算环境变量。
4. 模式 B 和文本解析都会用到百炼，具体调用方式在后续实现中确认。

## OSS（可选）

如果模式 B 需要保存音频，创建专用 Bucket 并配置生命周期规则，例如 1 天后自动删除。第一版可以只在内存中处理音频，不上云持久化。

## 服务端环境变量

| 变量名 | 说明 |
| --- | --- |
| `MYSQL_HOST` | RDS 内网或公网地址 |
| `MYSQL_PORT` | 默认 3306 |
| `MYSQL_USER` | 数据库用户名 |
| `MYSQL_PASSWORD` | 数据库密码 |
| `MYSQL_DATABASE` | 数据库名 |
| `API_TOKEN` | 客户端 Bearer Token 对应的服务端校验值 |
| `BAILIAN_API_KEY` | 百炼 API Key |
| `BAILIAN_BASE_URL` | 百炼端点，通用用 `https://dashscope.aliyuncs.com`，业务空间用 `https://<WORKSPACE_ID>.cn-beijing.maas.aliyuncs.com` |
| `BAILIAN_WORKSPACE_ID` | 可选，业务空间 ID |
| `BAILIAN_LLM_MODEL` | 文本解析模型名，推荐 `stepfun/step-3.7-flash` |
| `BAILIAN_ASR_MODEL` | 模式 B 语音转写模型名，推荐 `fun-asr-flash-2026-06-15` |
| `OSS_BUCKET` | 可选，临时音频 Bucket |
| `OSS_REGION` | 可选，OSS 地域 |

当前百炼账号鉴权正常，但免费额度已耗尽。云端联调前需要在百炼控制台充值，或关闭“仅使用免费额度”限制以启用按量付费。按用户选择，项目代码暂不自动修改该开关。

## 费用控制

- 函数计算和 API 网关个人使用通常按量计费，成本很低。
- RDS 是主要固定成本，选择最低规格并及时释放不再使用的实例。
- 百炼按调用量计费，限制音频 60 秒内，避免重复调用。
- 不使用资源时及时释放，避免持续扣费。

## 清理

测试结束后，删除函数计算、API 网关、RDS、OSS Bucket，并停止百炼相关调用，避免产生不必要的费用。
