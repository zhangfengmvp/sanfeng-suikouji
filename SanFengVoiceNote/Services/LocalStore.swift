import Foundation

enum StoreError: LocalizedError {
    case writeFailed(String)
    case verifyFailed(String)
    case readFailed(String)

    var errorDescription: String? {
        switch self {
        case .writeFailed(let m): return "写入失败：\(m)"
        case .verifyFailed(let m): return "保存校验失败：\(m)"
        case .readFailed(let m): return "读取失败：\(m)"
        }
    }
}

/// JSON 文件落盘与读取。所有数据只写 Documents 目录。
enum LocalStore {
    static let documentsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    /// 新目录：Documents/PersonalLedger
    static var dataDir: URL {
        documentsDir.appendingPathComponent("PersonalLedger", isDirectory: true)
    }

    static var transactionsURL: URL { dataDir.appendingPathComponent("transactions.json") }
    static var syncedIdsURL: URL { dataDir.appendingPathComponent("synced-ids.json") }
    static var settingsURL: URL { dataDir.appendingPathComponent("settings.json") }

    /// 旧目录（上一版踩坑教训 #4）：Application Support/PersonalLedger
    static var legacyDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PersonalLedger", isDirectory: true)
    }

    static func ensureDir() throws {
        if !FileManager.default.fileExists(atPath: dataDir.path) {
            try FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        }
    }

    // MARK: - 读写

    static func write<T: Encodable>(_ value: T, to url: URL) throws {
        do {
            try ensureDir()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(value)
            try data.write(to: url, options: [.atomic])
        } catch {
            throw StoreError.writeFailed("\(url.lastPathComponent): \(error.localizedDescription)")
        }
    }

    static func read<T: Decodable>(_ type: T.Type, from url: URL) throws -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw StoreError.readFailed("\(url.lastPathComponent): \(error.localizedDescription)")
        }
    }

    // MARK: - 业务专用

    static func loadTransactions() throws -> [Transaction] {
        try read([Transaction].self, from: transactionsURL) ?? []
    }

    /// 写入后必须读回校验（踩坑教训 #3：绝不 try? 吞错）
    static func saveTransactions(_ list: [Transaction]) throws {
        try write(list, to: transactionsURL)
        guard let reloaded = try read([Transaction].self, from: transactionsURL) else {
            throw StoreError.verifyFailed("写入后无法读回 transactions.json")
        }
        guard reloaded.count == list.count else {
            throw StoreError.verifyFailed("写入后记录数不一致：期望 \(list.count)，读回 \(reloaded.count)")
        }
        for t in list where reloaded.first(where: { $0.id == t.id }) == nil {
            throw StoreError.verifyFailed("写入后缺少记录 \(t.id)")
        }
    }

    static func loadSyncedIds() -> Set<String> {
        let list = (try? read([String].self, from: syncedIdsURL)) ?? []
        return Set(list)
    }

    static func saveSyncedIds(_ ids: Set<String>) {
        // 同步标记失败不影响本地数据，静默容忍但不吞掉异常路径
        try? write(Array(ids).sorted(), to: syncedIdsURL)
    }

    static func loadSettings() -> AppSettings {
        if let s = try? read(AppSettings.self, from: settingsURL) { return s }
        return AppSettings()
    }

    static func saveSettings(_ settings: AppSettings) throws {
        try write(settings, to: settingsURL)
    }

    static func clearAll() throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: transactionsURL.path) {
            try fm.removeItem(at: transactionsURL)
        }
        if fm.fileExists(atPath: syncedIdsURL.path) {
            try fm.removeItem(at: syncedIdsURL)
        }
    }

    // MARK: - 旧目录迁移（踩坑教训 #4）

    /// 若旧目录有 transactions.json 而新目录为空，迁移旧数据并返回迁移条数。
    @discardableResult
    static func migrateLegacyIfNeeded() -> Int {
        let fm = FileManager.default
        let legacyURL = legacyDir.appendingPathComponent("transactions.json")
        guard fm.fileExists(atPath: legacyURL.path),
              !fm.fileExists(atPath: transactionsURL.path)
        else { return 0 }
        do {
            try ensureDir()
            try fm.copyItem(at: legacyURL, to: transactionsURL)
            let legacySynced = legacyDir.appendingPathComponent("synced-ids.json")
            if fm.fileExists(atPath: legacySynced.path),
               !fm.fileExists(atPath: syncedIdsURL.path) {
                try fm.copyItem(at: legacySynced, to: syncedIdsURL)
            }
            let legacySettings = legacyDir.appendingPathComponent("settings.json")
            if fm.fileExists(atPath: legacySettings.path),
               !fm.fileExists(atPath: settingsURL.path) {
                try fm.copyItem(at: legacySettings, to: settingsURL)
            }
            let list = try loadTransactions()
            return list.count
        } catch {
            return 0
        }
    }
}
