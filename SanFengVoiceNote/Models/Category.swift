import Foundation

/// 分类：icon 使用 emoji（与交互稿一致：🍜 餐饮、🚗 交通、🛒 购物、💰 收入）。
/// 注意：这些不是 SF Symbols 名称，展示时必须用 Text 而非 Image(systemName:)。
struct Category: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    let type: TransactionType

    static let fallback: [Category] = [
        Category(id: "food", name: "餐饮", icon: "🍜", type: .expense),
        Category(id: "transport", name: "交通", icon: "🚗", type: .expense),
        Category(id: "shopping", name: "购物", icon: "🛒", type: .expense),
        Category(id: "daily", name: "日用", icon: "🧴", type: .expense),
        Category(id: "entertainment", name: "娱乐", icon: "🎮", type: .expense),
        Category(id: "health", name: "医疗", icon: "💊", type: .expense),
        Category(id: "housing", name: "住房", icon: "🏠", type: .expense),
        Category(id: "other_expense", name: "其他支出", icon: "🧾", type: .expense),
        Category(id: "salary", name: "工资", icon: "💰", type: .income),
        Category(id: "bonus", name: "奖金", icon: "🎁", type: .income),
        Category(id: "investment", name: "理财", icon: "📈", type: .income),
        Category(id: "other_income", name: "其他收入", icon: "💵", type: .income),
    ]

    static func name(for id: String) -> String {
        fallback.first(where: { $0.id == id })?.name ?? "未知分类"
    }

    static func icon(for id: String) -> String {
        fallback.first(where: { $0.id == id })?.icon ?? "🧾"
    }

    static func category(for id: String) -> Category? {
        fallback.first(where: { $0.id == id })
    }
}
