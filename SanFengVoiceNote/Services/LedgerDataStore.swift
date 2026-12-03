import Foundation
import Combine

/// 全局单一数据源（踩坑教训 #5）：三个页面订阅 $transactions 自动刷新。
final class LedgerDataStore: ObservableObject {
    static let shared = LedgerDataStore()

    @Published private(set) var transactions: [Transaction] = []
    @Published var settings: AppSettings {
        didSet { try? LocalStore.saveSettings(settings) }
    }
    @Published private(set) var syncedIds: Set<String> = []

    private init() {
        let migrated = LocalStore.migrateLegacyIfNeeded()
        if migrated > 0 {
            NSLog("从旧目录迁移了 \(migrated) 条账单")
        }
        transactions = (try? LocalStore.loadTransactions()) ?? []
        settings = LocalStore.loadSettings()
        syncedIds = LocalStore.loadSyncedIds()
    }

    /// 保存/编辑账单。写盘成功后 reload，失败抛错（绝不误报成功）。
    func save(_ transaction: Transaction) throws {
        var list = transactions
        if let idx = list.firstIndex(where: { $0.id == transaction.id }) {
            list[idx] = transaction
        } else {
            list.insert(transaction, at: 0)
        }
        try LocalStore.saveTransactions(list)
        transactions = try LocalStore.loadTransactions()
        NotificationCenter.default.post(name: .ledgerDataChanged, object: nil)
    }

    /// 删除账单，三处页面同步减少。
    func delete(_ id: String) throws {
        let list = transactions.filter { $0.id != id }
        try LocalStore.saveTransactions(list)
        transactions = try LocalStore.loadTransactions()
        var synced = syncedIds
        synced.remove(id)
        syncedIds = synced
        LocalStore.saveSyncedIds(synced)
        NotificationCenter.default.post(name: .ledgerDataChanged, object: nil)
    }

    /// 标记某账单已备份
    func markSynced(_ id: String) {
        var synced = syncedIds
        synced.insert(id)
        syncedIds = synced
        LocalStore.saveSyncedIds(synced)
    }

    var unsyncedTransactions: [Transaction] {
        transactions.filter { !syncedIds.contains($0.id) }
    }

    /// 修复历史账单日期：偏离 >90 天或晚于明天的记录归位到今天（保留时分秒）。
    @discardableResult
    func fixBrokenDates() throws -> Int {
        let calendar = Calendar.current
        let now = Date()
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        var fixed = 0
        var list = transactions
        for i in list.indices {
            guard let d = list[i].occurredDate else { continue }
            let days = calendar.dateComponents([.day], from: d, to: now).day ?? 0
            if days > 90 || d > tomorrow {
                var t = list[i]
                var comps = calendar.dateComponents([.hour, .minute, .second], from: d)
                let newDay = calendar.dateComponents([.year, .month, .day], from: now)
                comps.year = newDay.year
                comps.month = newDay.month
                comps.day = newDay.day
                let newDate = calendar.date(from: comps) ?? now
                t.occurredAt = Formatters.isoString(from: newDate)
                t.updatedAt = Formatters.isoString(from: Date())
                list[i] = t
                fixed += 1
            }
        }
        if fixed > 0 {
            try LocalStore.saveTransactions(list)
            transactions = try LocalStore.loadTransactions()
        }
        return fixed
    }

    /// 清空本地账单缓存。
    func clearAll() throws {
        try LocalStore.clearAll()
        transactions = []
        syncedIds = []
        NotificationCenter.default.post(name: .ledgerDataChanged, object: nil)
    }

    /// 手动重载
    func reload() {
        transactions = (try? LocalStore.loadTransactions()) ?? []
        syncedIds = LocalStore.loadSyncedIds()
    }
}

extension Notification.Name {
    static let ledgerDataChanged = Notification.Name("ledgerDataChanged")
}
