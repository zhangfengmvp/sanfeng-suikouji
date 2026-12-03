import Foundation
import Combine

/// 首页数据源：当月汇总 + 按「今天/昨天/M月d日」分组的明细。
/// 数据全部来自 LedgerDataStore 本地。
final class HomeViewModel: ObservableObject {
    struct DayGroup: Identifiable {
        let id: String          // dayKey
        let title: String       // "今天 · 12月3日"
        var transactions: [Transaction]
    }

    @Published var monthExpenseCents = 0
    @Published var monthIncomeCents = 0
    @Published var monthCount = 0
    @Published var dayGroups: [DayGroup] = []
    @Published var monthTitle: String = ""

    private var cancellables = Set<AnyCancellable>()

    init() {
        let store = LedgerDataStore.shared
        store.$transactions
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reload() }
            .store(in: &cancellables)
        reload()
    }

    var balanceCents: Int { monthIncomeCents - monthExpenseCents }

    func reload() {
        let store = LedgerDataStore.shared
        let (year, month) = MonthMath.currentYearMonth()
        monthTitle = MonthMath.displayTitle(year: year, month: month)
        guard let range = MonthMath.monthRange(forYear: year, month: month) else { return }

        let inMonth = store.transactions.filter { t in
            guard let d = t.occurredDate else { return false }
            return d >= range.start && d < range.end
        }
        monthExpenseCents = inMonth.filter { $0.type == .expense }.reduce(0) { $0 + $1.amountCents }
        monthIncomeCents = inMonth.filter { $0.type == .income }.reduce(0) { $0 + $1.amountCents }
        monthCount = inMonth.count

        // 按本地日期倒序分组
        let sorted = inMonth.sorted { (Formatters.date(fromISO: $0.occurredAt) ?? .distantPast) >
                                     (Formatters.date(fromISO: $1.occurredAt) ?? .distantPast) }
        var groups: [String: DayGroup] = [:]
        var order: [String] = []
        for t in sorted {
            let key = t.dayKey
            if groups[key] == nil {
                let title = Self.groupTitle(for: t)
                groups[key] = DayGroup(id: key, title: title, transactions: [])
                order.append(key)
            }
            groups[key]?.transactions.append(t)
        }
        dayGroups = order.compactMap { groups[$0] }
    }

    static func groupTitle(for t: Transaction) -> String {
        guard let d = t.occurredDate else { return "账单" }
        let day = Formatters.dayGroupTitle(from: d)
        if Calendar.current.isDateInToday(d) { return "今天 · " + day }
        if Calendar.current.isDateInYesterday(d) { return "昨天 · " + day }
        return day
    }
}
