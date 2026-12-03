# API 文档

Base URL 在 App 设置页配置，例如 `https://your-api-gateway.example.com`。所有接口均使用 HTTPS。

## 鉴权

请求头：

```text
Authorization: Bearer <API_TOKEN>
Content-Type: application/json
```

音频上传接口使用 `multipart/form-data`，鉴权方式相同。

## 通用错误响应

```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "请求参数不合法",
    "requestId": "req_123"
  }
}
```

常见错误码：

- `UNAUTHORIZED`：Token 无效或缺失。
- `VALIDATION_ERROR`：参数校验失败。
- `TRANSCRIBE_FAILED`：模式 B 语音转写失败。
- `PARSE_FAILED`：文本解析失败。
- `DATABASE_ERROR`：数据库错误。
- `NOT_FOUND`：账目不存在。

## 语音接口

### POST /v1/voice/parse-text

模式 A 使用，上传系统识别后的文本。

请求体：

```json
{
  "transcript": "午餐 38 块 5",
  "locale": "zh-CN",
  "clientRequestId": "uuid"
}
```

响应：

```json
{
  "transcript": "午餐 38 块 5",
  "source": "system",
  "type": "expense",
  "amountCents": 3850,
  "currency": "CNY",
  "categoryId": "food",
  "note": "午餐",
  "occurredAt": "2026-12-02T12:00:00+08:00",
  "confidence": 0.92
}
```

### POST /v1/voice/parse-audio

模式 B 使用，上传短音频。

请求：

```text
Content-Type: multipart/form-data

audio: 音频文件
locale: zh-CN
clientRequestId: uuid
```

响应与 `parse-text` 相同，`source` 为 `cloud`。

音频限制：建议 60 秒内，超过后客户端应提示缩短或改用手动记账。

## 账目接口

### GET /v1/transactions

查询参数：

- `from`：开始时间，ISO 8601。
- `to`：结束时间，ISO 8601。
- `q`：可选，备注搜索关键词。

响应为账目数组，字段见 `TransactionDTO`。

### POST /v1/transactions

请求体：

```json
{
  "id": "客户端生成的 UUID",
  "type": "expense",
  "amountCents": 3850,
  "currency": "CNY",
  "categoryId": "food",
  "note": "午餐",
  "occurredAt": "2026-12-02T12:00:00+08:00"
}
```

服务端使用 `id` 做幂等，重复提交不会生成重复账目。

### PUT /v1/transactions/{id}

请求体与创建接口相同，`id` 来自路径。响应为更新后的账目。

### DELETE /v1/transactions/{id}

删除账目，成功返回 `204 No Content`。

## 统计接口

### GET /v1/stats/monthly?month=2026-12

响应：

```json
{
  "month": "2026-12",
  "expenseCents": 128000,
  "incomeCents": 1200000,
  "balanceCents": 1072000,
  "categories": [
    {
      "categoryId": "food",
      "amountCents": 45000,
      "ratio": 0.35
    }
  ],
  "trend": [
    {
      "date": "2026-12-01",
      "expenseCents": 12000,
      "incomeCents": 0
    }
  ]
}
```

## 分类接口

### GET /v1/categories

返回支出和收入分类列表，包含分类 ID、名称、图标和类型。

## 数据结构

### TransactionDTO

```json
{
  "id": "uuid",
  "type": "expense | income",
  "amountCents": 3850,
  "currency": "CNY",
  "categoryId": "food",
  "note": "午餐",
  "occurredAt": "ISO 8601",
  "createdAt": "ISO 8601",
  "updatedAt": "ISO 8601"
}
```

### VoiceDraft

```json
{
  "transcript": "string",
  "source": "system | cloud",
  "type": "expense | income",
  "amountCents": 0,
  "currency": "CNY",
  "categoryId": "string | null",
  "note": "string | null",
  "occurredAt": "ISO 8601",
  "confidence": 0.0
}
```
