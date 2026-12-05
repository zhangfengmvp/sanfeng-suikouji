import SwiftUI
import Charts

struct StatsView: View {
    @EnvironmentObject private var store: LedgerDataStore
    @StateObject private var viewModel = StatsViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    monthSwitcher
                    summaryCard
                    if viewModel.summary.categoryBreakdown.isEmpty {
                        emptyState
                    } else {
                        donutCard
                        trendCard
                        categoryList
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("统计")
            .onAppear { viewModel.reload() }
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
    }

    private var summaryCard: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("支出").font(.caption).foregroundColor(.secondary)
                Text(Formatters.groupedAmountString(viewModel.summary.expenseCents))
                    .font(.title3.bold()).foregroundColor(.red)
            }
            Spacer()
            VStack(alignment: .center) {
                Text("收入").font(.caption).foregroundColor(.secondary)
                Text(Formatters.groupedAmountString(viewModel.summary.incomeCents))
                    .font(.title3.bold()).foregroundColor(.green)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text("结余").font(.caption).foregroundColor(.secondary)
                Text(Formatters.groupedAmountString(viewModel.summary.balanceCents))
                    .font(.title3.bold())
                    .foregroundColor(viewModel.summary.balanceCents >= 0 ? .primary : .red)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(16)
    }

    private var emptyState: some View {
        Text("本月暂无数据")
            .foregroundColor(.secondary)
            .padding(40)
    }

    private var donutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("分类支出占比").font(.headline)
            CategoryDonutChart(slices: viewModel.summary.categoryBreakdown)
                .frame(height: 220)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(16)
    }

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("每日收支趋势").font(.headline)
            TrendChart(points: viewModel.summary.dailyTrend)
                .frame(height: 220)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(16)
    }

    private var categoryList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("分类明细").font(.headline)
            ForEach(viewModel.summary.categoryBreakdown, id: \.category.id) { slice in
                HStack {
                    Text(slice.category.icon)
                    Text(slice.category.name)
                    Spacer()
                    Text(Formatters.amountString(slice.amountCents))
                    Text(String(format: "%.0f%%", slice.ratio * 100))
                        .foregroundColor(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
                .padding(.vertical, 4)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(16)
    }
}

/// 环形图
struct CategoryDonutChart: View {
    let slices: [StatsSummary.CategorySlice]

    var body: some View {
        if #available(iOS 17.0, *) {
            Chart(slices, id: \.category.id) { slice in
                SectorMark(
                    angle: .value("金额", slice.amountCents),
                    innerRadius: .ratio(0.55),
                    angularInset: 1.5
                )
                .foregroundStyle(by: .value("分类", slice.category.name))
                .cornerRadius(4)
            }
            .chartLegend(.hidden)
        } else {
            Text("图表需要 iOS 17+")
                .foregroundColor(.secondary)
        }
    }
}

/// 每日收支趋势：支出/收入两条独立折线。
/// 注意：两条线必须用 .foregroundStyle(by:) 声明 series 分组，
/// 否则 Swift Charts 会把所有点按顺序连成一条交错乱线。
struct TrendChart: View {
    let points: [StatsSummary.DailyTrendPoint]

    var body: some View {
        Chart {
            ForEach(points, id: \.date) { p in
                LineMark(
                    x: .value("日期", p.date, unit: .day),
                    y: .value("金额", p.expenseCents)
                )
                .foregroundStyle(by: .value("类型", "支出"))
                .symbol(by: .value("类型", "支出"))
                .interpolationMethod(.catmullRom)

                LineMark(
                    x: .value("日期", p.date, unit: .day),
                    y: .value("金额", p.incomeCents)
                )
                .foregroundStyle(by: .value("类型", "支出"))
                .symbol(by: .value("类型", "支出"))
                .interpolationMethod(.catmullRom)
            }
        }
        // 固定配色：支出红、收入绿（与汇总卡一致）
        .chartForegroundStyleScale(domain: ["支出": Color.red, "收入": Color.green])
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 5)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.day())
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing) { value in
                AxisGridLine()
                AxisValueLabel {
                    // 金额以元显示（内部为分）
                    if let cents = value.as(Int.self) {
                        Text("¥\(cents / 100)")
                            .font(.caption2)
                    }
                }
            }
        }
        .chartLegend(position: .top, alignment: .trailing)
    }
}
