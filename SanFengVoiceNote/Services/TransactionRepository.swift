import Foundation

/// 账单仓储：所有保存/删除入口统一走这里（含落盘校验）。
enum TransactionRepository {
    /// 新建一笔账单
    static func create(type: TransactionType,
                       amountCents: Int,
                       categoryId: String,
                       note: String?,
                       place: String?,
                       city: String?,
                       owner: String,
                       occurredAt: Date = Date(),
                       aiParsed: Bool = false) throws -> Transaction {
        guard amountCents > 0 else {
            throw StoreError.verifyFailed("金额必须大于 0")
        }
        let store = LedgerDataStore.shared
        let now = Formatters.isoString(from: Date())
        let t = Transaction(
            id: UUID().uuidString,
            type: type,
            amountCents: amountCents,
            currency: "CNY",
            categoryId: categoryId,
            note: note?.isEmpty == true ? nil : note,
            place: place?.isEmpty == true ? nil : place,
            city: (city?.isEmpty == true ? store.settings.defaultCity : city),
            owner: owner,
            occurredAt: Formatters.isoString(from: occurredAt),
            createdAt: now,
            updatedAt: now,
            aiParsed: aiParsed ? true : nil
        )
        try store.save(t)
        return t
    }

    /// 编辑账单（保留原 id / createdAt）
    static func update(_ transaction: Transaction) throws {
        var t = transaction
        t.updatedAt = Formatters.isoString(from: Date())
        if let p = t.place, p.isEmpty { t.place = nil }
        if let n = t.note, n.isEmpty { t.note = nil }
        try LedgerDataStore.shared.save(t)
    }

    /// 删除
    static func delete(_ id: String) throws {
        try LedgerDataStore.shared.delete(id)
    }

    /// 金额元字符串转分
    static func cents(fromYuan input: String) -> Int? {
        Formatters.cents(fromYuanInput: input)
    }
}
