import Foundation
import Combine

/// 统计页：100% 本地计算，禁止任何云端统计调用（踩坑教训 #2）。
final class StatsViewModel: ObservableObject {
    @Published var year: Int
    @Published var month: Int
    @Published var summary = StatsSummary()

    private var cancellables = Set<AnyCancellable>()

    init() {
        let cur = MonthMath.currentYearMonth()
        year = cur.year
        month = cur.month

        let store = LedgerDataStore.shared
        store.$transactions
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reload() }
            .store(in: &cancellables)
        $year.dropFirst().combineLatest($month.dropFirst())
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _ in self?.reload() }
            .store(in: &cancellables)
        reload()
    }

    var monthTitle: String { MonthMath.displayTitle(year: year, month: month) }

    func previousMonth() {
        let next = MonthMath.addMonths(year: year, month: month, delta: -1)
        year = next.year
        month = next.month
    }

    func nextMonth() {
        let next = MonthMath.addMonths(year: year, month: month, delta: 1)
        year = next.year
        month = next.month
    }

    func reload() {
        guard let range = MonthMath.monthRange(forYear: year, month: month) else { return }
        let all = LedgerDataStore.shared.transactions
        let inMonth = all.filter { t in
            guard let d = t.occurredDate else { return false }
            return d >= range.start && d < range.end
        }

        var summary = StatsSummary()
        let expenses = inMonth.filter { $0.type == .expense }
        let incomes = inMonth.filter { $0.type == .income }
        summary.expenseCents = expenses.reduce(0) { $0 + $1.amountCents }
        summary.incomeCents = incomes.reduce(0) { $0 + $1.amountCents }

        // 分类支出占比
        if summary.expenseCents > 0 {
            var byCategory: [String: Int] = [:]
            for t in expenses { byCategory[t.categoryId, default: 0] += t.amountCents }
            summary.categoryBreakdown = byCategory
                .sorted { $0.value > $1.value }
                .map { key, value in
                    StatsSummary.CategorySlice(
                        category: Category.category(for: key)
                            ?? Category(id: key, name: Category.name(for: key), icon: "tag", type: .expense),
                        amountCents: value,
                        ratio: Double(value) / Double(summary.expenseCents)
                    )
                }
        }

        // 每日收支趋势
        let calendar = MonthMath.calendar
        var byDay: [String: (Int, Int)] = [:]
        for t in inMonth {
            guard let d = t.occurredDate else { continue }
            let key = Formatters.dayKey(from: d)
            let cur = byDay[key] ?? (0, 0)
            byDay[key] = t.type == .expense ? (cur.0 + t.amountCents, cur.1) : (cur.0, cur.1 + t.amountCents)
        }
        var trend: [StatsSummary.DailyTrendPoint] = []
        var day = range.start
        while day < range.end {
            let key = Formatters.dayKey(from: day)
            let v = byDay[key] ?? (0, 0)
            trend.append(StatsSummary.DailyTrendPoint(date: day, expenseCents: v.0, incomeCents: v.1))
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? range.end
        }
        summary.dailyTrend = trend
        self.summary = summary
    }
}
