import Foundation
import Combine
import SwiftUI

/// 语音捕获悬浮层状态机（对应交互稿）：
/// idle(等待按住) → listening(按住录音) → parsing(解析) → result(结果卡+3秒倒计时) → 保存
/// 期间可重录（回 idle）/ 补全（暂停倒计时弹预填表单）/ 立即保存，超时自动保存。
final class VoiceCaptureViewModel: ObservableObject {
    enum Phase: Equatable {
        case idle        // 悬浮层已打开，等待按住麦克风（重录后回到这里）
        case listening   // 录音中，松手结束
        case parsing     // 已松手，等待最终识别文本与解析
        case result      // 结果卡展示 + 倒计时
    }

    @Published var phase: Phase = .idle
    /// 悬浮层显隐（RootTabView 的 FAB 按住时置 true）
    @Published var isPresented = false
    /// 实时转写文本
    @Published var displayText = ""
    /// 倒计时剩余秒数（3 → 0）
    @Published var countdownLeft = 3
    /// 结果卡展示的草稿
    @Published var resultDraft: VoiceDraft?
    @Published var errorMessage: String?
    /// 保存成功的新账单 id（RootTabView 观察后关层、切首页、滚动高亮）
    @Published var savedTransactionID: String?
    /// 补全表单（预填草稿）
    @Published var draftForEdit: VoiceDraft?
    /// 实时音频电平历史（波形图数据，越新越靠右），listening 时约 20Hz 推进
    @Published var levels: [CGFloat] = Array(repeating: 0, count: 48)
    private let maxLevels = 48

    let recognizer = SystemSpeechRecognizer()
    private var cancellables = Set<AnyCancellable>()
    private var countdownTask: Task<Void, Never>?
    private var hasFinalized = false

    init() {
        // 踩坑教训 #7：SystemSpeechRecognizer 是嵌套 ObservableObject，
        // 显式订阅并转发到本层。
        recognizer.$partialText
            .receive(on: DispatchQueue.main)
            .sink { [weak self] text in self?.displayText = text }
            .store(in: &cancellables)

        recognizer.$lastError
            .receive(on: DispatchQueue.main)
            .sink { [weak self] error in
                guard let self else { return }
                if let error {
                    self.errorMessage = error
                    if self.phase == .listening { self.phase = .idle }
                }
            }
            .store(in: &cancellables)

        recognizer.$audioLevel
            .receive(on: DispatchQueue.main)
            .sink { [weak self] level in
                guard let self else { return }
                self.levels.append(level)
                if self.levels.count > self.maxLevels {
                    self.levels.removeFirst(self.levels.count - self.maxLevels)
                }
            }
            .store(in: &cancellables)

        recognizer.onFinalResult = { [weak self] text in
            self?.handleFinalText(text)
        }
    }

    // MARK: - 按住 / 松手

    /// App 启动时预热：提前请求权限、预建识别器与音频引擎，按住时秒开
    func warmUp() {
        recognizer.warmUp()
    }

    /// 按住（FAB 或悬浮层麦克风）：立即进入聆听态
    func startCapture() {
        guard phase != .listening else { return }
        cancelCountdown()
        hasFinalized = false
        errorMessage = nil
        displayText = ""
        resultDraft = nil
        levels = Array(repeating: 0, count: maxLevels)
        phase = .listening
        recognizer.start()
    }

    /// 松手：结束识别，等待最终文本
    func endCapture() {
        guard phase == .listening else { return }
        phase = .parsing
        levels = Array(repeating: 0, count: maxLevels)
        if recognizer.isRecording {
            recognizer.stop()
        } else {
            // 权限弹窗等场景下识别尚未真正启动：3 秒后回落等待态
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                guard let self, self.phase == .parsing else { return }
                self.phase = .idle
                if self.errorMessage == nil {
                    self.errorMessage = "未捕获到语音，请再按住说话"
                }
            }
        }
    }

    private func handleFinalText(_ text: String) {
        guard !hasFinalized else { return }
        hasFinalized = true

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            phase = .idle
            errorMessage = "未识别到内容，请再试一次"
            return
        }

        Task { @MainActor in
            let city = LedgerDataStore.shared.settings.defaultCity
            // 先跑本地规则（日期 100% 本地判断，并作为兜底结果）
            let local = VoiceDraftParser.parse(transcript: trimmed, city: city)
            // 再优先交给 DeepSeek；未配置 Key / 服务异常 / 结果无效时自动回落本地
            let draft = await DeepSeekParser.enhanceDraft(local, transcript: trimmed)
            self.displayText = trimmed
            self.resultDraft = draft
            self.phase = .result
            self.beginCountdown()
        }
    }

    // MARK: - 倒计时与保存

    private func beginCountdown() {
        cancelCountdown()
        countdownTask = Task { @MainActor in
            countdownLeft = 3
            while countdownLeft > 0 {
                do { try await Task.sleep(nanoseconds: 1_000_000_000) }
                catch { return } // 被取消
                countdownLeft -= 1
            }
            saveAndClose()
        }
    }

    func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
    }

    /// 重录：清空结果卡，回等待按住态（麦克风按钮重新出现）
    func reRecord() {
        cancelCountdown()
        resultDraft = nil
        displayText = ""
        levels = Array(repeating: 0, count: maxLevels)
        phase = .idle
    }

    /// 补全：暂停倒计时，弹预填表单
    func editDraft() {
        cancelCountdown()
        guard let draft = resultDraft else { return }
        draftForEdit = draft
    }

    /// 补全表单关闭后：结束整个流程（保存成功由 onSaved 回调先设置 savedTransactionID）
    func editFinished() {
        draftForEdit = nil
        resultDraft = nil
        phase = .idle
        isPresented = false
    }

    /// 立即保存
    func saveNow() {
        cancelCountdown()
        saveAndClose()
    }

    private func saveAndClose() {
        guard let draft = resultDraft else { return }
        guard let cents = draft.amountCents, cents > 0 else {
            // 没解析出金额：不自动保存，转补全表单
            draftForEdit = draft
            resultDraft = nil
            phase = .idle
            return
        }
        do {
            let t = try TransactionRepository.create(
                type: draft.type,
                amountCents: cents,
                categoryId: draft.categoryId,
                note: draft.note,
                place: draft.place,
                city: draft.city,
                owner: OwnerID.me,
                occurredAt: draft.occurredAt,
                aiParsed: draft.aiEnhanced
            )
            resultDraft = nil
            phase = .idle
            savedTransactionID = t.id
            isPresented = false
        } catch {
            // 保存校验失败必须明确报错，绝不误报成功（踩坑教训 #3）
            errorMessage = "保存失败：\(error.localizedDescription)"
            draftForEdit = draft
        }
    }

    /// 关闭悬浮层（取消识别、倒计时与结果）
    func dismiss() {
        cancelCountdown()
        if recognizer.isRecording { recognizer.cancel() }
        phase = .idle
        displayText = ""
        resultDraft = nil
        errorMessage = nil
        isPresented = false
    }
}
