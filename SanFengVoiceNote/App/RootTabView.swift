import SwiftUI

/// 首页 / 明细 / 统计 / 设置 + 中央 FAB 语音入口 + 悬浮识别层。
/// 交互稿定稿版：FAB 全局唯一语音入口，按住即开始识别（不跳页）。
struct RootTabView: View {
    @EnvironmentObject private var store: LedgerDataStore
    @State private var selectedTab = 0
    @State private var showManualForm = false
    @State private var showReminderAlert = false
    /// 最近一次语音保存的新账单 id（用于首页滚动定位 + 3 秒高亮）
    @State private var highlightTransactionID: String?
    @StateObject private var captureVM = VoiceCaptureViewModel()

    var body: some View {
        baseView
            .sheet(isPresented: $showManualForm) {
                TransactionFormView(draft: nil)
            }
            .sheet(item: $captureVM.draftForEdit) { draft in
                NavigationStack {
                    TransactionFormView(draft: draft,
                                        onSaved: { t in captureVM.savedTransactionID = t.id })
                }
            }
            .onAppear {
                LocationService.shared.requestIfNeeded()
                // 预热语音识别（权限/识别器/音频引擎），按住 FAB 时秒开
                captureVM.warmUp()
            }
            .modifier(CaptureFlowHandlers(captureVM: captureVM,
                                          selectedTab: $selectedTab,
                                          highlightTransactionID: $highlightTransactionID,
                                          showReminderAlert: $showReminderAlert))
    }

    // MARK: - 主结构

    private var baseView: some View {
        ZStack {
            Group {
                switch selectedTab {
                case 0: HomeView(onManualRecord: { showManualForm = true },
                                 highlightTransactionID: $highlightTransactionID)
                case 1: LedgerListView()
                case 2: StatsView()
                default: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // 自定义底栏：内容自动避开（含滚动区），FAB 嵌在底栏中央槽位
        .safeAreaInset(edge: .bottom, spacing: 0) {
            tabBar
        }
        .overlay {
            VoiceCaptureOverlayView(vm: captureVM)
        }
    }

    // MARK: - 底栏

    private var tabBar: some View {
        HStack(spacing: 0) {
            tabButton(0, title: "首页", icon: "house")
            tabButton(1, title: "明细", icon: "list.bullet")
            Color.clear
                .frame(width: 72)
                .overlay { captureButton.offset(y: -26) }
            tabButton(2, title: "统计", icon: "chart.pie")
            tabButton(3, title: "设置", icon: "gearshape")
        }
        .padding(.horizontal, 6)
        .frame(height: 62)
        .background(
            Rectangle()
                .fill(.thinMaterial)
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.black.opacity(0.06)).frame(height: 0.5)
                }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func tabButton(_ tag: Int, title: String, icon: String) -> some View {
        Button {
            selectedTab = tag
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .foregroundColor(selectedTab == tag ? Color(red: 0.42, green: 0.36, blue: 0.9) : Color.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 中央 FAB（按住即识别）

    private var captureButton: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.36, blue: 0.9),
                                              Color(red: 0.61, green: 0.42, blue: 0.9)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 62, height: 62)
                .shadow(color: Color(red: 0.42, green: 0.36, blue: 0.9).opacity(0.5), radius: 10, y: 4)
            if captureVM.phase == .listening {
                Circle()
                    .fill(Color(red: 0.94, green: 0.26, blue: 0.37))
                    .frame(width: 62, height: 62)
            }
            Image(systemName: "mic.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(.white)
        }
        .overlay {
            // UIKit touchesBegan：手指接触瞬间即触发，无 DragGesture 判定延迟
            PressDetector(
                onPress: {
                    guard !captureVM.isPresented else { return }
                    captureVM.isPresented = true
                    captureVM.startCapture()
                },
                onRelease: { captureVM.endCapture() }
            )
        }
        .accessibilityLabel("按住开始语音记账")
    }
}

// MARK: - 语音闭环联动（拆分 modifier，避免 body 类型检查超时）

private struct CaptureFlowHandlers: ViewModifier {
    @ObservedObject var captureVM: VoiceCaptureViewModel
    @Binding var selectedTab: Int
    @Binding var highlightTransactionID: String?
    @Binding var showReminderAlert: Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: captureVM.savedTransactionID) { id in
                guard let id else { return }
                // 保存成功 → 悬浮层收起 → 回首页 → 定位高亮 3 秒
                selectedTab = 0
                highlightTransactionID = id
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) {
                    if highlightTransactionID == id { highlightTransactionID = nil }
                }
                captureVM.savedTransactionID = nil
            }
            .onChange(of: captureVM.draftForEdit) { item in
                // 补全表单关闭（保存或取消）后结束整个语音流程
                if item == nil && captureVM.isPresented {
                    captureVM.editFinished()
                }
            }
            .alert("记账提醒", isPresented: $showReminderAlert) {
                Button("好的", role: .cancel) {}
            } message: {
                Text("每天 21:00 提醒记账（演示占位）")
            }
    }
}
