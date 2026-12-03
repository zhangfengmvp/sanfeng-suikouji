import SwiftUI

/// 语音捕获悬浮层（对应交互稿）：
/// 底部半屏深色面板：状态行 + 波形 + 实时转写 + 结果卡（3 秒倒计时）+ 按住麦克风。
/// 结果确认阶段隐藏麦克风；重录后重新出现。
struct VoiceCaptureOverlayView: View {
    @ObservedObject var vm: VoiceCaptureViewModel
    @EnvironmentObject private var store: LedgerDataStore

    var body: some View {
        ZStack(alignment: .bottom) {
            if vm.isPresented {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .transition(.opacity)
                panel
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeOut(duration: 0.12), value: vm.isPresented)
    }

    // MARK: - 面板

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            waveform
            transcript
            statusExtra

            switch vm.phase {
            case .result:
                resultCard
            case .parsing:
                HStack(spacing: 8) {
                    ProgressView().tint(.white)
                    Text("正在解析…").font(.footnote).foregroundColor(.white.opacity(0.8))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
            default:
                micZone
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.14, blue: 0.31),
                                              Color(red: 0.08, green: 0.07, blue: 0.16)],
                                     startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private var header: some View {
        HStack {
            Text(statusText)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white.opacity(0.92))
            Spacer()
            Button {
                vm.dismiss()
            } label: {
                Text("✕ 关闭")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.75))
            }
        }
    }

    private var statusText: String {
        if let error = vm.errorMessage { return error }
        switch vm.phase {
        case .idle: return "语音记账 · 按住麦克风说话"
        case .listening: return "● 正在聆听 · 松手结束识别"
        case .parsing: return "识别中…"
        case .result: return "识别完成 · \(max(vm.countdownLeft, 0)) 秒后自动保存"
        }
    }

    private var waveform: some View {
        WaveformView(levels: vm.levels, active: vm.phase == .listening)
            .frame(maxWidth: .infinity)
            .frame(height: 72)
    }

    private var transcript: some View {
        Group {
            if vm.displayText.isEmpty {
                Text(vm.phase == .result ? "（本次语音内容）" : "按住下方麦克风，说一句话记账…")
                    .foregroundColor(.white.opacity(0.45))
            } else {
                Text(vm.displayText)
                    .foregroundColor(.white)
            }
        }
        .font(.title3.weight(.medium))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.white.opacity(0.08))
        .cornerRadius(16)
    }

    @ViewBuilder
    private var statusExtra: some View {
        if vm.phase == .idle, vm.errorMessage == nil {
            Text("说一句话即可完成记账，如：昨天在美团点了黄焖鸡外卖三十二块五")
                .font(.caption)
                .foregroundColor(.white.opacity(0.5))
        }
    }

    // MARK: - 麦克风（录音 / 等待按住时显示）

    private var micZone: some View {
        VStack(spacing: 10) {
            MicHoldButton(phase: vm.phase)
                .overlay {
                    PressDetector(
                        onPress: { vm.startCapture() },
                        onRelease: { vm.endCapture() }
                    )
                }
            Text(vm.phase == .listening ? "松手结束识别 · 文字实时转写中" : "按住说话 · 松手结束")
                .font(.footnote)
                .foregroundColor(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    // MARK: - 结果卡

    private var resultCard: some View {
        Group {
            if let draft = vm.resultDraft {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Text("识别结果 · 已为您准备好")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.65))
                        if draft.aiEnhanced {
                            // DeepSeek 解析被采纳的辨识标识
                            Text("✨ AI 解析")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    Capsule().fill(LinearGradient(colors: [Color(red: 0.85, green: 0.35, blue: 0.95),
                                                                           Color(red: 0.42, green: 0.36, blue: 0.9)],
                                                                  startPoint: .leading, endPoint: .trailing))
                                )
                        }
                        Spacer()
                    }

                    amountText(for: draft)

                    chips(for: draft)

                    HStack(spacing: 8) {
                        resultButton("🔄 重录") { vm.reRecord() }
                        resultButton("✍️ 补全") { vm.editDraft() }
                        Button {
                            vm.saveNow()
                        } label: {
                            Text("✓ 保存")
                                .font(.system(size: 15, weight: .heavy))
                                .foregroundColor(.white)
                                .frame(height: 40)
                                .frame(maxWidth: .infinity)
                                .background(
                                    Capsule().fill(LinearGradient(colors: [Color(red: 0.42, green: 0.36, blue: 0.9),
                                                                           Color(red: 0.61, green: 0.42, blue: 0.9)],
                                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                                )
                        }
                        .layoutPriority(1)
                    }

                    countdownBar
                }
                .padding(16)
                .background(Color.white.opacity(0.09))
                .cornerRadius(18)
                .padding(.top, 2)
            }
        }
    }

    private func amountText(for draft: VoiceDraft) -> some View {
        Group {
            if let cents = draft.amountCents, cents > 0 {
                Text((draft.type == .expense ? "-¥" : "+¥")
                     + String(format: "%.2f", Double(cents) / 100.0))
                    .font(.system(size: 30, weight: .heavy))
            } else {
                Text("金额待补全")
                    .font(.system(size: 20, weight: .heavy))
            }
        }
        .foregroundColor(.white)
    }

    private func chips(for draft: VoiceDraft) -> some View {
        FlowChips {
            chip("\(Category.icon(for: draft.categoryId)) \(Category.name(for: draft.categoryId))")
            if let place = draft.place, !place.isEmpty { chip("📍 " + place) }
            chip("📅 " + relativeDayText(draft.occurredAt))
            chip("👤 我")
            if let city = draft.city, !city.isEmpty { chip("🏙 " + city) }
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundColor(.white.opacity(0.9))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.white.opacity(0.14)))
    }

    private var countdownBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: geo.size.width * CGFloat(max(vm.countdownLeft, 0)) / 3.0)
                        .animation(.linear(duration: 0.98), value: vm.countdownLeft)
                }
            }
            .frame(height: 6)

            HStack {
                Text("\(max(vm.countdownLeft, 0)) 秒后自动保存 · 可重录或补全")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.7))
                Spacer()
            }
        }
    }

    private func resultButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.85))
                .frame(height: 40)
                .frame(maxWidth: .infinity)
                .background(
                    Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1)
                )
        }
    }

    private func relativeDayText(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "今天" }
        if Calendar.current.isDateInYesterday(date) { return "昨天" }
        if let dayBefore = Calendar.current.date(byAdding: .day, value: -2, to: Date()),
           Calendar.current.isDate(date, inSameDayAs: dayBefore) { return "前天" }
        return Formatters.dayGroupTitle(from: date)
    }
}

// MARK: - 波形（真实音频电平驱动的渐变丝带单曲线）

/// 一条平滑波动曲线为主，叠若干渐隐副线形成霓虹丝带纵深（参考交互图）：
/// - 振幅包络来自麦克风 RMS 电平历史（说话越大声波峰越高，静音回落为细平线）
/// - 曲线用二次贝塞尔平滑，随时间缓慢流动
/// - 沿 x 方向粉红→紫→青蓝渐变，主线带发光
private struct WaveformView: View {
    /// 电平历史（0...1），索引小 = 更早
    var levels: [CGFloat]
    var active: Bool

    var body: some View {
        TimelineView(.animation(paused: !active)) { timeline in
            Canvas { ctx, size in
                draw(ctx: &ctx, size: size,
                     phase: CGFloat(timeline.date.timeIntervalSinceReferenceDate * 2.0))
            }
        }
    }

    /// 霓虹渐变（左粉红 → 中紫 → 右青蓝）
    private func shading(width: CGFloat) -> GraphicsContext.Shading {
        .linearGradient(
            Gradient(colors: [
                Color(red: 1.0, green: 0.36, blue: 0.45),
                Color(red: 0.88, green: 0.35, blue: 0.95),
                Color(red: 0.42, green: 0.36, blue: 0.95),
                Color(red: 0.18, green: 0.88, blue: 0.95),
            ]),
            startPoint: .zero,
            endPoint: CGPoint(x: width, y: 0))
    }

    private func draw(ctx: inout GraphicsContext, size: CGSize, phase: CGFloat) {
        let mid = size.height / 2
        let maxAmp = mid * 0.88

        // 基线
        var axis = Path()
        axis.move(to: CGPoint(x: 0, y: mid))
        axis.addLine(to: CGPoint(x: size.width, y: mid))
        ctx.stroke(axis, with: .color(.white.opacity(active ? 0.10 : 0.06)), lineWidth: 1)

        // 包络：平滑插值电平历史，小声也可见（pow 提亮），静音时接近平线
        func envelope(_ t: CGFloat) -> CGFloat {
            let n = levels.count
            guard n > 1 else { return levels.first ?? 0 }
            let pos = min(max(t, 0), 1) * CGFloat(n - 1)
            let i = min(max(Int(pos), 0), n - 2)
            let f = pos - CGFloat(i)
            let s = f * f * (3 - 2 * f) // smoothstep
            let raw = levels[i] + (levels[i + 1] - levels[i]) * s
            return active ? 0.08 + 0.92 * pow(min(1, max(0, raw)), 0.62)
                          : 0.06 * pow(min(1, max(0, raw)), 0.62)
        }

        // 用二次贝塞尔把采样点连成平滑单曲线
        func curve(ampScale: CGFloat, phaseOffset: CGFloat) -> Path {
            let steps = max(Int(size.width / 3), 48)
            var points: [CGPoint] = []
            points.reserveCapacity(steps + 1)
            for j in 0...steps {
                let t = CGFloat(j) / CGFloat(steps)
                let a = maxAmp * envelope(t) * ampScale
                let y = mid - a * sin(2 * .pi * t * 1.6 - phase + phaseOffset)
                points.append(CGPoint(x: t * size.width, y: y))
            }
            var p = Path()
            p.move(to: points[0])
            for i in 1..<points.count {
                let m = CGPoint(x: (points[i - 1].x + points[i].x) / 2,
                                y: (points[i - 1].y + points[i].y) / 2)
                if i == 1 { p.addLine(to: m) }
                else { p.addQuadCurve(to: m, control: points[i - 1]) }
            }
            if let last = points.last { p.addLine(to: last) }
            return p
        }

        // 副线（丝带纵深）：同走势、振幅递减、相位微偏、透明度渐隐
        for k in stride(from: 7, through: 1, by: -1) {
            let c = CGFloat(k)
            let path = curve(ampScale: 1 - c * 0.085, phaseOffset: c * 0.15)
            ctx.opacity = 0.42 * (1 - c / 9)
            ctx.stroke(path, with: shading(width: size.width), lineWidth: 1.0)
        }

        // 主线：粗低透明描边模拟发光 + 亮细线
        let main = curve(ampScale: 1, phaseOffset: 0)
        ctx.opacity = active ? 0.18 : 0.08
        ctx.stroke(main, with: shading(width: size.width), lineWidth: 9)
        ctx.opacity = active ? 1.0 : 0.4
        ctx.stroke(main, with: shading(width: size.width), lineWidth: 2.4)
        ctx.opacity = 1
    }
}

// MARK: - 按住麦克风按钮

private struct MicHoldButton: View {
    var phase: VoiceCaptureViewModel.Phase
    @State private var pulsing = false

    private var isListening: Bool { phase == .listening }

    var body: some View {
        ZStack {
            if isListening {
                Circle()
                    .stroke(Color(red: 0.94, green: 0.26, blue: 0.37).opacity(0.5), lineWidth: 2)
                    .frame(width: 108, height: 108)
                    .scaleEffect(pulsing ? 1.25 : 0.9)
                    .opacity(pulsing ? 0 : 0.8)
                    .animation(.easeOut(duration: 1.1).repeatForever(autoreverses: false), value: pulsing)
            }
            Circle()
                .fill(isListening
                      ? AnyShapeStyle(Color(red: 0.94, green: 0.26, blue: 0.37))
                      : AnyShapeStyle(LinearGradient(colors: [Color(red: 0.42, green: 0.36, blue: 0.9),
                                                              Color(red: 0.61, green: 0.42, blue: 0.9)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing)))
                .frame(width: 84, height: 84)
                .shadow(color: isListening ? Color.red.opacity(0.45) : Color.indigo.opacity(0.4),
                        radius: isListening ? 16 : 10)
            Image(systemName: "mic.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundColor(.white)
        }
        .onAppear { pulsing = isListening }
        .onChange(of: phase) { _ in pulsing = isListening }
        .accessibilityLabel(isListening ? "松手结束识别" : "按住开始识别")
    }
}

// MARK: - 简易流式布局（结果卡芯片）

private struct FlowChips<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        // 芯片数量固定且短，一行放不下时用系统换行布局
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], alignment: .leading, spacing: 8) {
            content
        }
    }
}

extension VoiceDraft: Identifiable {
    var id: String { transcript }
}
