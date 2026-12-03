import Foundation

/// 统一格式化工具：ISO8601 时间戳、金额、本地日期分组。
/// 明细页分组标题必须走这里，禁止直接显示 ISO 原始字符串。
enum Formatters {
    /// 存储用：ISO8601 UTC（带秒）
    static let iso8601: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// 兼容解析：支持带毫秒 / 带时区偏移的 ISO8601
    static let iso8601Flexible: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func date(fromISO string: String) -> Date? {
        if let d = iso8601.date(from: string) { return d }
        if let d = iso8601Flexible.date(from: string) { return d }
        // 兜底：iOS 17 的 formatter 对部分自定义偏移格式失败时尝试 DateParser
        return fallbackDateFormatter.date(from: string)
    }

    private static let fallbackDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZ"
        return f
    }()

    static func isoString(from date: Date) -> String {
        iso8601.string(from: date)
    }

    // MARK: - 本地时区日期

    /// 明细分组标题："12月3日"
    static func dayGroupTitle(from date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.timeZone = TimeZone.current
        f.dateFormat = "M月d日"
        return f.string(from: date)
    }

    /// 分组 key："2026-12-03"（本地时区）
    static func dayKey(from date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// 完整时间："2026年12月3日 12:30"
    static func fullLocalString(from date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy年M月d日 HH:mm"
        return f.string(from: date)
    }

    /// 表单日期选择用："2026-12-03"
    static func shortDateString(from date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func date(fromShortString string: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: string)
    }

    // MARK: - 金额

    /// "¥30.00"（分 → 元）
    static func amountString(_ cents: Int, withSymbol: Bool = true) -> String {
        let yuan = Double(cents) / 100.0
        let s = String(format: "%.2f", yuan)
        return withSymbol ? "¥" + s : s
    }

    /// 统计卡片用："¥1,280.00"
    static func groupedAmountString(_ cents: Int) -> String {
        let yuan = Double(cents) / 100.0
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.groupingSeparator = ","
        let s = f.string(from: NSNumber(value: yuan)) ?? String(format: "%.2f", yuan)
        return "¥" + s
    }

    /// 用户输入的元字符串 → 分（失败返回 nil）
    static func cents(fromYuanInput input: String) -> Int? {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        guard let yuan = Double(trimmed), yuan.isFinite, yuan >= 0 else { return nil }
        return Int((yuan * 100).rounded())
    }
}
