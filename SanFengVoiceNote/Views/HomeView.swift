import SwiftUI

/// 首页（交互稿定稿版）：
/// 汇总卡与快捷区固定不动，仅明细列表滚动；语音保存的新账单滚动定位 + 高亮 3 秒。
struct HomeView: View {
    @EnvironmentObject private var store: LedgerDataStore
    @StateObject private var viewModel = HomeViewModel()
    var onManualRecord: () -> Void = {}
    @Binding var highlightTransactionID: String?
    @State private var showReminderAlert = false
    /// 点击账单行进入编辑（与明细页一致）
    @State private var editingTransaction: Transaction?
    /// 签名 1 天内到期：打开 App 弹窗提醒
    @State private var showExpiryAlert = false

    private let accent = Color(red: 0.42, green: 0.36, blue: 0.9)
    private let accentLight = Color(red: 0.61, green: 0.42, blue: 0.9)

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                summaryCard
                quickActions
                detailList
            }
            .background(Color(.systemGroupedBackground))
            .sheet(item: $editingTransaction) { t in
                // 编辑保存后回首页：刷新数据并滚动定位高亮
                TransactionFormView(existing: t) { saved in
                    highlightTransactionID = saved.id
                    viewModel.reload()
                }
            }
            .navigationTitle("三丰随口记")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                // 先本地加载，任何网络任务放独立 Task（踩坑教训 #6）
                viewModel.reload()
                // 免费签名 1 天内到期 → 弹窗提醒
                if let days = ProvisionChecker.daysRemaining(), days <= 1 {
                    showExpiryAlert = true
                }
            }
            .alert("签名即将到期", isPresented: $showExpiryAlert) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text(expiryMessage)
            }
        }
    }

    // MARK: - 汇总卡（固定）

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(viewModel.monthTitle)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.85))
            Text("结余 " + Formatters.groupedAmountString(viewModel.balanceCents))
                .font(.system(size: 24, weight: .heavy))
                .foregroundColor(.white)
                .padding(.top, 4)
            HStack(alignment: .top, spacing: 22) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("支出").font(.system(size: 11)).foregroundColor(.white.opacity(0.8))
                    Text(Formatters.groupedAmountString(viewModel.monthExpenseCents))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Color(red: 1, green: 0.84, blue: 0.87))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("收入").font(.system(size: 11)).foregroundColor(.white.opacity(0.8))
                    Text(Formatters.groupedAmountString(viewModel.monthIncomeCents))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Color(red: 0.82, green: 1, blue: 0.91))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text("本月记账").font(.system(size: 11)).foregroundColor(.white.opacity(0.8))
                    Text("\(viewModel.monthCount) 笔")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            .padding(.top, 6)
            signatureFooter
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(LinearGradient(colors: [accent, accentLight],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    /// 免费签名有效期（汇总卡底部小字；剩余 ≤2 天高亮提醒）
    @ViewBuilder
    private var signatureFooter: some View {
        if let exp = ProvisionChecker.expirationDate() {
            let days = ProvisionChecker.daysRemaining() ?? 0
            HStack(spacing: 6) {
                if days <= 2 { Text("⚠️") }
                Text("签名有效至 \(Text(exp, format: .dateTime.year().month().day())) · 剩 \(days) 天")
                    .font(.system(size: 11, weight: days <= 2 ? .semibold : .regular))
                    .foregroundColor(.white.opacity(days <= 2 ? 1 : 0.65))
            }
            .padding(.top, 8)
        }
    }

    /// 到期弹窗文案（daysRemaining ≤ 1 时触发）
    private var expiryMessage: String {
        let days = ProvisionChecker.daysRemaining() ?? 0
        let when = days <= 0 ? "今天" : "明天"
        return "免费签名将于\(when)到期。Mac 上运行 sanfeng-suikouji/scripts/resign.sh 可立即续期（CodeBuddy 自动化每天凌晨与上午也会自动执行）。到期未续签 App 将暂时无法打开，数据不会丢失，续签后一切照旧。"
    }

    // MARK: - 快捷区（固定，仅手动记/提醒；语音入口统一为中央 FAB）

    private var quickActions: some View {
        HStack(spacing: 10) {
            Button(action: onManualRecord) {
                HStack(spacing: 9) {
                    Text("✏️").font(.system(size: 15))
                        .frame(width: 28, height: 28)
                        .background(Color.green.opacity(0.12))
                        .cornerRadius(10)
                    Text("手动记").font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color(.secondarySystemGroupedBackground))
                .cornerRadius(14)
            }
            .buttonStyle(.plain)

            Button {
                showReminderAlert = true
            } label: {
                HStack(spacing: 9) {
                    Text("⏰").font(.system(size: 15))
                        .frame(width: 28, height: 28)
                        .background(Color.orange.opacity(0.14))
                        .cornerRadius(10)
                    Text("提醒").font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color(.secondarySystemGroupedBackground))
                .cornerRadius(14)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .alert("记账提醒", isPresented: $showReminderAlert) {
            Button("好的", role: .cancel) {}
        } message: {
            Text("每天 21:00 提醒记账（演示占位）")
        }
    }

    // MARK: - 明细（独立滚动，支持与明细页一致的左滑删除）

    private var detailList: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(viewModel.dayGroups) { group in
                    Section {
                        ForEach(group.transactions) { t in
                            Button {
                                editingTransaction = t
                            } label: {
                                TransactionRow(transaction: t,
                                               isHighlighted: t.id == highlightTransactionID)
                            }
                            .buttonStyle(.plain)
                            .id(t.id)
                            .listRowInsets(EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14))
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    deleteTransaction(t)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        Text(group.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.secondary)
                            .textCase(nil)
                    }
                }

                if viewModel.dayGroups.isEmpty {
                    Section {
                        VStack(spacing: 8) {
                            Text("还没有账单")
                                .font(.headline)
                            Text("按住底部麦克风说一句话，记一笔试试")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                        .listRowBackground(Color.clear)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color(.systemGroupedBackground))
            .onChange(of: highlightTransactionID) { id in
                guard let id else { return }
                // 等列表刷新后滚动定位到新账单
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        proxy.scrollTo(id, anchor: .top)
                    }
                }
            }
        }
    }

    private func deleteTransaction(_ t: Transaction) {
        withAnimation {
            try? LedgerDataStore.shared.delete(t.id)
        }
        viewModel.reload()
        if highlightTransactionID == t.id { highlightTransactionID = nil }
    }
}
