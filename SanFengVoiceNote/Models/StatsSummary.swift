import Foundation

struct StatsSummary: Equatable {
    var expenseCents: Int = 0
    var incomeCents: Int = 0

    var balanceCents: Int { incomeCents - expenseCents }

    var categoryBreakdown: [CategorySlice] = []
    var dailyTrend: [DailyTrendPoint] = []

    struct CategorySlice: Equatable {
        let category: Category
        let amountCents: Int
        let ratio: Double
    }

    struct DailyTrendPoint: Equatable {
        let date: Date
        let expenseCents: Int
        let incomeCents: Int
    }
}

struct VoiceDraft: Equatable {
    var transcript: String
    var type: TransactionType
    var amountCents: Int?
    var categoryId: String
    var note: String?
    var place: String?
    var occurredAt: Date
    var city: String?
    /// 本轮解析是否由 DeepSeek 成功产出（结果卡显示 AI 标识）
    var aiEnhanced: Bool = false

    var isValid: Bool { (amountCents ?? 0) > 0 }
}
