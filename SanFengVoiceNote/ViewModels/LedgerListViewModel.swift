import Foundation
import Combine

struct DayGroup: Identifiable {
    let dayKey: String
    let title: String
    let items: [Transaction]
    var expenseCents: Int
    var incomeCents: Int
    var id: String { dayKey }
}

/// 明细页：按月切换、本地日期分组、搜索、月度小计。
final class LedgerListViewModel: ObservableObject {
    @Published var year: Int
    @Published var month: Int
    @Published var searchText: String = ""
    @Published var groups: [DayGroup] = []
    @Published var monthExpenseCents = 0
    @Published var monthIncomeCents = 0

    private var cancellables = Set<AnyCancellable>()

    init() {
        let cur = MonthMath.currentYearMonth()
        year = cur.year
        month = cur.month

        let store = LedgerDataStore.shared
        Publishers.CombineLatest(store.$transactions, $searchText.debounce(for: 0.2, scheduler: DispatchQueue.main))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _ in self?.reload() }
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
        let store = LedgerDataStore.shared
        guard let range = MonthMath.monthRange(forYear: year, month: month) else { return }

        var list = store.transactions.filter { t in
            guard let d = t.occurredDate else { return false }
            return d >= range.start && d < range.end
        }
        list.sort { (Formatters.date(fromISO: $0.occurredAt) ?? .distantPast) >
                    (Formatters.date(fromISO: $1.occurredAt) ?? .distantPast) }

        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !keyword.isEmpty {
            list = list.filter { t in
                (t.note?.localizedCaseInsensitiveContains(keyword) ?? false)
                || Category.name(for: t.categoryId).localizedCaseInsensitiveContains(keyword)
                || (t.place?.localizedCaseInsensitiveContains(keyword) ?? false)
            }
        }

        monthExpenseCents = list.filter { $0.type == .expense }.reduce(0) { $0 + $1.amountCents }
        monthIncomeCents = list.filter { $0.type == .income }.reduce(0) { $0 + $1.amountCents }

        // 按本地日期分组（踩坑教训 #9：禁止显示 ISO 原始字符串）
        var order: [String] = []
        var buckets: [String: [Transaction]] = [:]
        for t in list {
            let key = t.dayKey
            if buckets[key] == nil { order.append(key) }
            buckets[key, default: []].append(t)
        }
        groups = order.map { key in
            let items = buckets[key] ?? []
            let title = key.split(separator: "-").joined(separator: "/") // 2026-12-02 → 2026/12/02
            return DayGroup(
                dayKey: key,
                title: monthDayTitle(fromKey: key),
                items: items,
                expenseCents: items.filter { $0.type == .expense }.reduce(0) { $0 + $1.amountCents },
                incomeCents: items.filter { $0.type == .income }.reduce(0) { $0 + $1.amountCents }
            )
        }
    }

    /// "2026-12-02" → "12月2日"
    private func monthDayTitle(fromKey key: String) -> String {
        guard let date = Formatters.date(fromShortString: key) else { return key }
        return Formatters.dayGroupTitle(from: date)
    }
}
