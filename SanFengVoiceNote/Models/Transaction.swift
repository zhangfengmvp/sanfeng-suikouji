import Foundation

enum TransactionType: String, Codable, CaseIterable, Identifiable {
    case expense
    case income

    var id: String { rawValue }

    var displayName: String {
        self == .expense ? "支出" : "收入"
    }
}

struct Transaction: Codable, Identifiable, Equatable {
    let id: String
    var type: TransactionType
    var amountCents: Int
    var currency: String
    var categoryId: String
    var note: String?
    var place: String?
    var city: String?
    var owner: String
    var occurredAt: String
    var createdAt: String
    var updatedAt: String
    /// 语音解析字段由 DeepSeek 产出并被采纳时置 true；历史数据无此字段（nil）视为 false
    var aiParsed: Bool?

    var occurredDate: Date? {
        Formatters.date(fromISO: occurredAt)
    }

    var dayKey: String {
        occurredDate.map { Formatters.dayKey(from: $0) } ?? occurredAt
    }
}
