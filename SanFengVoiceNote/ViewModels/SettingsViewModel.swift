import Foundation
import Combine

/// 设置页：API Key（钥匙串）、默认城市、定位开关、成员、云备份、修复日期、清空缓存。
final class SettingsViewModel: ObservableObject {
    @Published var deepSeekKeyInput: String = ""
    @Published var hasStoredKey: Bool = false
    /// 用户可自行选择明文展示或隐藏（默认隐藏）
    @Published var revealKey: Bool = false
    @Published var message: String?
    @Published var isBusy: Bool = false
    /// DeepSeek 可用性检测
    @Published var testingKey = false
    @Published var keyTestResult: String?

    private var cancellables = Set<AnyCancellable>()

    init() {
        hasStoredKey = (DeepSeekKeyStore.loadKey()?.isEmpty == false)
        LedgerDataStore.shared.$settings
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    var settings: AppSettings { LedgerDataStore.shared.settings }

    func updateSettings(_ apply: @escaping (inout AppSettings) -> Void) {
        var s = LedgerDataStore.shared.settings
        apply(&s)
        LedgerDataStore.shared.settings = s
    }

    // MARK: - DeepSeek Key

    /// 已保存 Key 的展示文本：明文或掩码（用户可切换）
    var storedKeyDisplay: String {
        guard let key = DeepSeekKeyStore.loadKey(), !key.isEmpty else { return "未配置" }
        if revealKey { return key }
        if key.count <= 8 { return String(repeating: "•", count: key.count) }
        return String(key.prefix(4)) + "••••••••" + String(key.suffix(4))
    }

    func saveDeepSeekKey() {
        let key = deepSeekKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            message = "请输入有效的 API Key"
            return
        }
        if DeepSeekKeyStore.saveKey(key) {
            hasStoredKey = true
            deepSeekKeyInput = ""
            message = "API Key 已保存到钥匙串"
        } else {
            message = "保存钥匙串失败"
        }
    }

    func deleteDeepSeekKey() {
        DeepSeekKeyStore.deleteKey()
        hasStoredKey = false
        keyTestResult = nil
        message = "API Key 已删除"
    }

    /// 用极小请求实测 DeepSeek 服务是否可用（含 Key 有效性、余额、网络连通与响应耗时）
    func testDeepSeekKey() {
        guard !testingKey else { return }
        testingKey = true
        keyTestResult = nil
        Task { @MainActor in
            defer { testingKey = false }
            let (ok, msg) = await DeepSeekParser.checkAvailability()
            keyTestResult = (ok ? "✅ " : "⚠️ ") + msg
        }
    }

    // MARK: - 云备份

    func backupToCloud() {
        isBusy = true
        message = nil
        Task { @MainActor in
            defer { isBusy = false }
            do {
                let r = try await CloudBackupService.backup()
                if r.uploaded == 0 && r.failed == 0 {
                    message = "没有需要备份的账单"
                } else if r.failed == 0 {
                    message = "备份成功：\(r.uploaded) 条"
                } else {
                    message = "部分失败：成功 \(r.uploaded) 条，失败 \(r.failed) 条（不影响本地数据）"
                }
            } catch {
                message = "备份失败：\(error.localizedDescription)（本地数据不受影响）"
            }
        }
    }

    func restoreFromCloud() {
        isBusy = true
        message = nil
        Task { @MainActor in
            defer { isBusy = false }
            do {
                let count = try await CloudBackupService.restore()
                message = count > 0 ? "恢复成功：新增 \(count) 条账单" : "云端没有新的账单可恢复"
            } catch {
                message = "恢复失败：\(error.localizedDescription)"
            }
        }
    }

    // MARK: - 修复历史日期

    func fixBrokenDates() {
        do {
            let n = try LedgerDataStore.shared.fixBrokenDates()
            message = n > 0 ? "已修复 \(n) 条历史账单日期" : "没有需要修复的账单"
        } catch {
            message = "修复失败：\(error.localizedDescription)"
        }
    }

    // MARK: - 清空本地缓存

    func clearLocalData() {
        do {
            try LedgerDataStore.shared.clearAll()
            message = "本地账单已清空（云端备份可用于恢复）"
        } catch {
            message = "清空失败：\(error.localizedDescription)"
        }
    }

    func memberName(for id: String) -> String {
        settings.memberName(for: id)
    }
}
