import Foundation

/// 月份运算：用于明细/统计页按月切换，生成 [月初, 次月初) 的区间。
enum MonthMath {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone.current
        return c
    }()

    /// "2026-12" → [月初, 次月初)
    static func monthRange(forYear year: Int, month: Int) -> (start: Date, end: Date)? {
        guard month >= 1, month <= 12,
              var start = calendar.date(from: DateComponents(year: year, month: month, day: 1, hour: 0, minute: 0, second: 0))
        else { return nil }
        let comps = calendar.dateComponents([.year, .month], from: start)
        guard let y = comps.year, let m = comps.month else { return nil }
        let nextMonth = m == 12 ? 1 : m + 1
        let nextYear = m == 12 ? y + 1 : y
        guard let end = calendar.date(from: DateComponents(year: nextYear, month: nextMonth, day: 1, hour: 0, minute: 0, second: 0))
        else { return nil }
        _ = start
        return (start, end)
    }

    /// 当前年月
    static func currentYearMonth(now: Date = Date()) -> (year: Int, month: Int) {
        let c = calendar.dateComponents([.year, .month], from: now)
        return (c.year ?? 2026, c.month ?? 1)
    }

    /// 月份加减：month=1 表示下个月，-1 表示上个月（自动跨年）
    static func addMonths(year: Int, month: Int, delta: Int) -> (year: Int, month: Int) {
        var m = month + delta
        var y = year
        while m > 12 { m -= 12; y += 1 }
        while m < 1 { m += 12; y -= 1 }
        return (y, m)
    }

    /// "2026-12" 显示标题："2026年12月"
    static func displayTitle(year: Int, month: Int) -> String {
        "\(year)年\(month)月"
    }
}
