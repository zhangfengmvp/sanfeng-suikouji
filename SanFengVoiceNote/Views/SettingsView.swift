import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: LedgerDataStore
    @StateObject private var viewModel = SettingsViewModel()
    @State private var confirmClear = false
    @State private var confirmRestore = false

    var body: some View {
        NavigationStack {
            Form {
                deepSeekSection
                locationSection
                memberSection
                cloudSection
                maintenanceSection
                if let message = viewModel.message {
                    Section {
                        Text(message)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("设置")
        }
    }

    private var deepSeekSection: some View {
        Section {
            HStack {
                Text("状态")
                Spacer()
                Text(viewModel.hasStoredKey ? "已保存（钥匙串）" : "未配置（可选）")
                    .foregroundColor(viewModel.hasStoredKey ? .green : .secondary)
            }
            HStack {
                Text("已保存的 Key")
                Spacer()
                Text(viewModel.storedKeyDisplay)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Toggle("明文显示 API Key", isOn: $viewModel.revealKey)
            HStack {
                Group {
                    if viewModel.revealKey {
                        TextField("DeepSeek API Key（可选）", text: $viewModel.deepSeekKeyInput)
                    } else {
                        SecureField("DeepSeek API Key（可选）", text: $viewModel.deepSeekKeyInput)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.footnote, design: .monospaced))
            }
            Button("保存 API Key") { viewModel.saveDeepSeekKey() }
            Button {
                viewModel.testDeepSeekKey()
            } label: {
                HStack(spacing: 8) {
                    if viewModel.testingKey {
                        ProgressView().scaleEffect(0.75)
                    }
                    Text("检测解析可用性")
                }
            }
            .disabled(viewModel.testingKey)
            if let result = viewModel.keyTestResult {
                Text(result)
                    .font(.footnote)
                    .foregroundColor(result.hasPrefix("✅") ? .green : .orange)
            }
            if viewModel.hasStoredKey {
                Button("删除 API Key", role: .destructive) { viewModel.deleteDeepSeekKey() }
            }
        } header: {
            Text("DeepSeek 智能解析（优先）")
        } footer: {
            Text("语音转文字后优先由 DeepSeek 解析；未配置 Key、网络或服务异常时自动回落本地规则，不配置也能正常使用。日期始终由 App 本地判断。Key 只存钥匙串。")
        }
    }

    private var locationSection: some View {
        Section("位置信息") {
            HStack {
                Text("默认城市")
                Spacer()
                TextField("北京", text: Binding(
                    get: { store.settings.defaultCity },
                    set: { newValue in viewModel.updateSettings { $0.defaultCity = newValue } }
                ))
                .multilineTextAlignment(.trailing)
            }
            Toggle("定位自动识别城市/区县", isOn: Binding(
                get: { store.settings.useLocationForCity },
                set: { newValue in
                    viewModel.updateSettings { $0.useLocationForCity = newValue }
                    if newValue { LocationService.shared.requestIfNeeded() }
                }
            ))
            Button("测试定位解析") {
                viewModel.isBusy = true
                LocationService.shared.resolveCity { city in
                    DispatchQueue.main.async {
                        viewModel.isBusy = false
                        viewModel.message = city != nil
                            ? "当前城市/区县：\(city!)"
                            : "定位不可用，将使用默认城市（不影响记账）"
                    }
                }
            }
        }
    }

    private var memberSection: some View {
        Section {
            HStack {
                Text("本人显示名")
                Spacer()
                TextField("我", text: Binding(
                    get: { store.settings.ownerMeName },
                    set: { newValue in viewModel.updateSettings { $0.ownerMeName = newValue } }
                ))
                .multilineTextAlignment(.trailing)
                .submitLabel(.done)
            }
            HStack {
                Text("配偶显示名")
                Spacer()
                TextField("配偶", text: Binding(
                    get: { store.settings.ownerSpouseName },
                    set: { newValue in viewModel.updateSettings { $0.ownerSpouseName = newValue } }
                ))
                .multilineTextAlignment(.trailing)
                .submitLabel(.done)
            }
        } header: {
            Text("成员管理")
        } footer: {
            Text("账单只记录归属（本人/配偶），不保存名称。改名后立即对全部历史账单生效，无需更新历史数据；留空时显示默认名。")
        }
    }

    private var cloudSection: some View {
        Section {
            HStack {
                Text("接口地址")
                Spacer()
                TextField("https://example.com", text: Binding(
                    get: { store.settings.apiBaseURL },
                    set: { newValue in viewModel.updateSettings { $0.apiBaseURL = newValue } }
                ))
                .multilineTextAlignment(.trailing)
            }
            SecureField("访问 Token", text: Binding(
                get: { store.settings.apiToken },
                set: { newValue in viewModel.updateSettings { $0.apiToken = newValue } }
            ))
            Button {
                viewModel.backupToCloud()
            } label: {
                HStack {
                    Text("备份到云端")
                    if viewModel.isBusy { Spacer(); ProgressView() }
                }
            }
            Button("从云端恢复") { confirmRestore = true }
        } header: {
            Text("云端备份（可选）")
        } footer: {
            Text("仅用于备份与恢复。备份失败不影响本地使用；恢复按 id 合并去重。")
        }
    }

    private var maintenanceSection: some View {
        Section {
            Button("修复历史账单日期") { viewModel.fixBrokenDates() }
            Button("清空本地数据", role: .destructive) { confirmClear = true }
            HStack {
                Text("本地账单数")
                Spacer()
                Text("\(store.transactions.count)")
                    .foregroundColor(.secondary)
            }
        } header: {
            Text("维护")
        } footer: {
            Text("清空前建议先备份到云端，之后可通过“从云端恢复”找回。")
        }
        .alert("确认清空本地数据？", isPresented: $confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { viewModel.clearLocalData() }
        } message: {
            Text("本地账单将被删除，云端备份仍可用于恢复。")
        }
        .alert("确认从云端恢复？", isPresented: $confirmRestore) {
            Button("取消", role: .cancel) {}
            Button("恢复") { viewModel.restoreFromCloud() }
        } message: {
            Text("云端账单将与本地按 id 合并去重。")
        }
    }
}
