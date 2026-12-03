import Foundation

/// 云端备份（用途仅是备份与恢复，失败不阻塞本地使用）。
/// POST /v1/transactions 备份；GET /v1/transactions 恢复并按 id 合并去重。
enum CloudBackupService {

    struct BackupResult {
        var uploaded: Int
        var failed: Int
    }

    private static func baseConfig() throws -> (URL, String) {
        let settings = LedgerDataStore.shared.settings
        let base = settings.apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = settings.apiToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, let url = URL(string: base) else {
            throw StoreError.writeFailed("请先在设置中配置云端接口地址")
        }
        return (url, token)
    }

    /// 备份未同步的账单到云端
    static func backup() async throws -> BackupResult {
        let (base, token) = try baseConfig()
        let store = LedgerDataStore.shared
        let unsynced = store.unsyncedTransactions
        guard !unsynced.isEmpty else { return BackupResult(uploaded: 0, failed: 0) }

        var uploaded = 0
        var failed = 0
        for t in unsynced {
            let endpoint = base.appendingPathComponent("v1/transactions")
            var req = URLRequest(url: endpoint)
            req.httpMethod = "POST"
            req.timeoutInterval = 15
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if !token.isEmpty {
                req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
            let body: [String: Any] = [
                "id": t.id,
                "type": t.type.rawValue,
                "amountCents": t.amountCents,
                "currency": t.currency,
                "categoryId": t.categoryId,
                "note": t.note as Any,
                "place": t.place as Any,
                "city": t.city as Any,
                "owner": t.owner,
                "occurredAt": t.occurredAt,
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            do {
                let (_, resp) = try await URLSession.shared.data(for: req)
                if let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                    store.markSynced(t.id)
                    uploaded += 1
                } else {
                    failed += 1
                }
            } catch {
                failed += 1
            }
        }
        return BackupResult(uploaded: uploaded, failed: failed)
    }

    /// 从云端恢复：拉取账单并与本地按 id 合并去重
    static func restore() async throws -> Int {
        let (base, token) = try baseConfig()
        let endpoint = base.appendingPathComponent("v1/transactions")
        var req = URLRequest(url: endpoint)
        req.httpMethod = "GET"
        req.timeoutInterval = 15
        if !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            throw StoreError.readFailed("云端接口返回 HTTP \((resp as? HTTPURLResponse)?.statusCode ?? -1)")
        }
        let remote = try JSONDecoder().decode([Transaction].self, from: data)

        let store = LedgerDataStore.shared
        let existingIds = Set(store.transactions.map(\.id))
        let toAdd = remote.filter { !existingIds.contains($0.id) }
        guard !toAdd.isEmpty else { return 0 }

        var list = store.transactions
        list.append(contentsOf: toAdd)
        try LocalStore.saveTransactions(list)
        store.reload()
        NotificationCenter.default.post(name: .ledgerDataChanged, object: nil)
        return toAdd.count
    }
}
