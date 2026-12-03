import Foundation

/// DeepSeek 优先解析：仅解析 金额/类型/分类/备注/地点。
/// 绝不解析日期——日期一律由 App 本地判断（需求硬性要求）。
/// 任何原因（未配置 Key / 网络 / 超时 / 返回异常 / 字段无效）不可用时，
/// 调用方自动回落到 VoiceDraftParser 的本地结果；不强制用户配置 API Key。
enum DeepSeekParser {

    struct ParseResult: Codable {
        let type: String?          // expense / income
        let amountYuan: Double?
        let categoryId: String?
        let note: String?
        let place: String?
        let city: String?          // 文本中出现的省市/区县，如 山西太原/太原；没提则 null
    }

    private static let systemPrompt = """
    你是中文记账解析助手。从一句话中抽取：type(expense/income)、amountYuan(数字)、categoryId(可选: food/transport/shopping/daily/entertainment/health/housing/other_expense/salary/bonus/investment/other_income)、note、place(消费渠道或场所，如 美团/京东/淘宝/楼下超市/加油站；原句没提则为 null)、city(原句中提到的省份/城市/区县，如 山西太原、太原、杭州；省市连写时合并输出，如"山西太原"；原句没提地名则为 null)。
    禁止输出 occurredAt 或任何日期字段。只输出 JSON，不要解释。
    """

    static func parse(transcript: String, apiKey: String) async throws -> ParseResult {
        guard let url = URL(string: "https://api.deepseek.com/chat/completions") else {
            throw StoreError.readFailed("DeepSeek URL 无效")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        // 快速失败：服务不可用时尽快回落本地，避免用户长时间等待
        req.timeoutInterval = 5
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let body: [String: Any] = [
            "model": "deepseek-chat",
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": transcript],
            ],
            "temperature": 0,
            "response_format": ["type": "json_object"],
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw StoreError.readFailed("DeepSeek 请求失败（HTTP \((response as? HTTPURLResponse)?.statusCode ?? -1)）")
        }

        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let choices = root?["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]
        guard let content = message?["content"] as? String,
              let jsonData = content.data(using: .utf8) else {
            throw StoreError.readFailed("DeepSeek 返回内容无法解析")
        }
        return try JSONDecoder().decode(ParseResult.self, from: jsonData)
    }

    /// 以本地草稿为基础，DeepSeek 成功则优先采用其解析字段；
    /// 任何原因不可用/结果无效则原样返回本地草稿（兜底）。
    /// 日期字段（occurredAt）永远不覆盖，始终使用本地判断结果。
    static func enhanceDraft(_ local: VoiceDraft, transcript: String) async -> VoiceDraft {
        guard let key = DeepSeekKeyStore.loadKey(), !key.isEmpty else { return local }
        do {
            let r = try await parse(transcript: transcript, apiKey: key)
            var d = local
            var gotAnything = false
            if let cents = r.amountYuan.map({ Int(($0 * 100).rounded()) }), cents > 0 {
                d.amountCents = cents
                gotAnything = true
            }
            if let t = r.type, t == "income" || t == "expense" {
                d.type = (t == "income") ? .income : .expense
                gotAnything = true
            }
            if let c = r.categoryId, Category.category(for: c) != nil {
                d.categoryId = c
                gotAnything = true
            }
            if let n = r.note, !n.isEmpty {
                d.note = n
                gotAnything = true
            }
            if let p = r.place, !p.isEmpty {
                d.place = p
                gotAnything = true
            }
            if let ct = r.city, !ct.isEmpty {
                // 文本中的地名优先于定位/默认城市；place 若重复包含地名则剥离
                d.city = ct
                if let p = d.place, p.contains(ct) {
                    var stripped = p.replacingOccurrences(of: ct, with: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    stripped = stripped.hasPrefix("的") ? String(stripped.dropFirst()) : stripped
                    d.place = stripped.isEmpty ? nil : stripped
                }
                gotAnything = true
            }
            // 全空结果视为服务异常，回落本地
            if gotAnything { d.aiEnhanced = true }
            return gotAnything ? d : local
        } catch {
            return local
        }
    }

    // MARK: - 可用性检测（设置页）

    /// 用一个极小请求探测 DeepSeek 服务是否可用；返回 (是否可用, 展示消息)
    static func checkAvailability() async -> (ok: Bool, message: String) {
        guard let key = DeepSeekKeyStore.loadKey(), !key.isEmpty else {
            return (false, "未配置 API Key，语音解析将走本地兜底规则")
        }
        let start = Date()
        do {
            guard let url = URL(string: "https://api.deepseek.com/chat/completions") else {
                return (false, "服务地址无效")
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 15
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            let body: [String: Any] = [
                "model": "deepseek-chat",
                "messages": [["role": "user", "content": "hi"]],
                "max_tokens": 1,
                "temperature": 0,
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (_, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            let elapsed = String(format: "%.1f", Date().timeIntervalSince(start))
            switch code {
            case 200:
                return (true, "可用 · 响应 \(elapsed) 秒")
            case 401:
                return (false, "API Key 无效（HTTP 401），请检查后重新保存")
            case 402:
                return (false, "账户余额不足（HTTP 402），解析将走本地兜底")
            default:
                return (false, "服务异常（HTTP \(code)），解析将自动走本地兜底")
            }
        } catch {
            return (false, "连接失败：\(error.localizedDescription)")
        }
    }
}
