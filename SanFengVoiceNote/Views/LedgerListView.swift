import SwiftUI

struct LedgerListView: View {
    @EnvironmentObject private var store: LedgerDataStore
    @StateObject private var viewModel = LedgerListViewModel()
    @State private var editingTransaction: Transaction?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                monthSwitcher
                subtotalBar
                searchField
                if viewModel.groups.isEmpty {
                    emptyState
                } else {
                    listContent
                }
            }
            .navigationTitle("明细")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                // 先本地加载；网络（如云端分类增强）放独立 Task，不阻塞首屏
                viewModel.reload()
                Task {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
            }
            .sheet(item: $editingTransaction) { t in
                TransactionFormView(existing: t)
            }
        }
    }

    private var monthSwitcher: some View {
        HStack {
            Button { viewModel.previousMonth() } label: {
                Image(systemName: "chevron.left")
            }
            Spacer()
            Text(viewModel.monthTitle).font(.headline)
            Spacer()
            Button { viewModel.nextMonth() } label: {
                Image(systemName: "chevron.right")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
    }

    private var subtotalBar: some View {
        HStack {
            Text("支出 " + Formatters.groupedAmountString(viewModel.monthExpenseCents))
                .foregroundColor(.red)
            Spacer()
            Text("收入 " + Formatters.groupedAmountString(viewModel.monthIncomeCents))
                .foregroundColor(.green)
        }
        .font(.subheadline)
        .padding(.horizontal)
        .padding(.bottom, 4)
    }

    private var searchField: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField("搜索备注/分类/地点", text: $viewModel.searchText)
                .textFieldStyle(.plain)
            if !viewModel.searchText.isEmpty {
                Button { viewModel.searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                }
            }
        }
        .padding(8)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(10)
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private var emptyState: some View {
        VStack {
            Text("本月暂无账单")
                .foregroundColor(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var listContent: some View {
        List {
            ForEach(viewModel.groups) { group in
                Section(header: groupHeader(group)) {
                    ForEach(group.items) { t in
                        Button {
                            editingTransaction = t
                        } label: {
                            TransactionRow(transaction: t)
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        deleteItems(in: group, at: offsets)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func groupHeader(_ group: DayGroup) -> some View {
        HStack {
            Text(group.title)
            Spacer()
            Text("支出 " + Formatters.amountString(group.expenseCents))
                .foregroundColor(.red)
            if group.incomeCents > 0 {
                Text("收入 " + Formatters.amountString(group.incomeCents))
                    .foregroundColor(.green)
            }
        }
        .font(.subheadline)
    }

    private func deleteItems(in group: DayGroup, at offsets: IndexSet) {
        let items = group.items
        for index in offsets {
            let t = items[index]
            try? LedgerDataStore.shared.delete(t.id)
        }
    }
}
