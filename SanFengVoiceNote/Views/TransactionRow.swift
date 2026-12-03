import SwiftUI

struct TransactionRow: View {
    @EnvironmentObject private var store: LedgerDataStore
    let transaction: Transaction
    /// 刚保存的新账单：紫色高亮 + 左侧竖条，3 秒后由父级取消
    var isHighlighted: Bool = false

    private let accent = Color(red: 0.42, green: 0.36, blue: 0.9)

    var body: some View {
        HStack(spacing: 12) {
            Text(Category.icon(for: transaction.categoryId))
                .font(.system(size: 20))
                .frame(width: 42, height: 42)
                .background(Color(.tertiarySystemFill))
                .cornerRadius(14)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(transaction.note ?? Category.name(for: transaction.categoryId))
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let place = transaction.place {
                        Text(place)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Color(red: 0.3, green: 0.42, blue: 0.96))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color(red: 0.92, green: 0.94, blue: 1))
                            .cornerRadius(20)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    if transaction.aiParsed == true {
                        Text("✨AI")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(LinearGradient(colors: [Color(red: 0.85, green: 0.35, blue: 0.95),
                                                                       Color(red: 0.42, green: 0.36, blue: 0.9)],
                                                              startPoint: .leading, endPoint: .trailing))
                            )
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                HStack(spacing: 4) {
                    Text(Category.name(for: transaction.categoryId))
                    if let city = transaction.city {
                        Text(" · " + city)
                    }
                    Text(" · " + store.settings.memberName(for: transaction.owner))
                }
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: 0)

            Text((transaction.type == .expense ? "-" : "+") + Formatters.amountString(transaction.amountCents))
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(transaction.type == .expense ? .primary : .green)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.vertical, 6)
        .background(highlightBackground)
        .overlay(alignment: .leading) { highlightBar }
        .cornerRadius(12)
    }

    /// 高亮：紫色渐隐背景（对应交互稿 hl 动画）
    private var highlightBackground: some View {
        Color(accent)
            .opacity(isHighlighted ? 0.16 : 0)
    }

    /// 高亮左侧紫色竖条
    @ViewBuilder
    private var highlightBar: some View {
        if isHighlighted {
            HStack {
                RoundedRectangle(cornerRadius: 3)
                    .fill(accent)
                    .frame(width: 3)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 10)
            .transition(.opacity)
        }
    }
}
