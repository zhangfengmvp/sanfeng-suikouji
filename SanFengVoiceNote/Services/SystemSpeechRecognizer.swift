import Foundation
import AVFAudio
import Speech

/// 系统语音识别（嵌套 ObservableObject，变化由 VoiceRecorderViewModel 显式转发）。
/// 同时发布实时音频电平（audioLevel）供波形图渲染。
/// 启动提速：App 启动时 warmUp() 预请求权限/预建引擎；已授权时 start() 走同步快路径。
final class SystemSpeechRecognizer: ObservableObject {
    @Published var partialText: String = ""
    @Published var isRecording: Bool = false
    @Published var lastError: String?
    /// 归一化实时音量 0...1（RMS，带平滑），tap 回调线程计算、主线程发布
    @Published var audioLevel: CGFloat = 0

    private var engine = AVAudioEngine()
    private var bufferRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    /// 区分"主动停止"与"真实异常"（踩坑教训 #8）
    private var stoppedManually = false
    private var tapInstalled = false
    /// 识别器只创建一次（每次新建会重复加载内部引擎，拖慢启动）
    private lazy var cachedRecognizer: SFSpeechRecognizer? = makeRecognizer()
    private var smoothedLevel: Float = 0

    /// 停止后回调最终识别文本（主动停止且无文本回调空串，不算失败）
    var onFinalResult: ((String) -> Void)?

    static func requestAuthorization(_ completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                completion(status == .authorized)
            }
        }
    }

    private func makeRecognizer() -> SFSpeechRecognizer? {
        SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
            ?? SFSpeechRecognizer()
    }

    // MARK: - 预热（App 启动时调用，用户按住前把准备工作做完）

    func warmUp() {
        // 提前发起权限请求（已授权时立即回调，首次则提前弹窗，用户按住时无需再等）
        AVAudioSession.sharedInstance().requestRecordPermission { _ in }
        SFSpeechRecognizer.requestAuthorization { _ in }
        // 预实例化识别器（加载内部资源）、预创建输入节点并 prepare 引擎
        _ = cachedRecognizer
        let input = engine.inputNode
        _ = input.outputFormat(forBus: 0)
        engine.prepare()
    }

    /// 权限都已授权 → 可同步启动，跳过两次异步回调链
    private static var permissionsGranted: Bool {
        AVAudioSession.sharedInstance().recordPermission == .granted
            && SFSpeechRecognizer.authorizationStatus() == .authorized
    }

    // MARK: - 启动 / 停止

    func start() {
        stoppedManually = false
        lastError = nil
        partialText = ""
        smoothedLevel = 0

        if Self.permissionsGranted {
            // 快路径：无异步等待，立即开始录音
            beginSession()
            return
        }

        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            guard let strongSelf = self else { return }
            guard granted else {
                strongSelf.lastError = "麦克风权限被拒绝，请到系统设置开启"
                return
            }
            SFSpeechRecognizer.requestAuthorization { status in
                DispatchQueue.main.async {
                    guard status == .authorized else {
                        strongSelf.lastError = "语音识别权限被拒绝，请到系统设置开启"
                        return
                    }
                    strongSelf.beginSession()
                }
            }
        }
    }

    private func beginSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            bufferRequest = req

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            if tapInstalled {
                input.removeTap(onBus: 0)
                tapInstalled = false
            }
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
                guard let self else { return }
                self.bufferRequest?.append(buffer)
                self.publishLevel(for: buffer)
            }
            tapInstalled = true

            engine.prepare()
            try engine.start()

            recognitionTask = cachedRecognizer?.recognitionTask(with: req) { [weak self] result, error in
                guard let strongSelf = self else { return }
                if let result {
                    DispatchQueue.main.async {
                        strongSelf.partialText = result.bestTranscription.formattedString
                    }
                    if result.isFinal {
                        strongSelf.finishWithFinalText()
                    }
                }
                if let error {
                    if !strongSelf.stoppedManually {
                        DispatchQueue.main.async {
                            strongSelf.lastError = "识别失败：\(error.localizedDescription)"
                            strongSelf.teardown()
                        }
                    }
                }
            }
            isRecording = true
        } catch {
            lastError = "无法启动录音：\(error.localizedDescription)"
            teardown()
        }
    }

    /// 由音频 buffer 计算 RMS 音量，平滑后发布到主线程（约 20Hz）
    private func publishLevel(for buffer: AVAudioPCMBuffer) {
        guard let data = buffer.floatChannelData?[0] else { return }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return }
        var sum: Float = 0
        for i in 0..<frames {
            let s = data[i]
            sum += s * s
        }
        let rms = sqrt(sum / Float(frames))
        // 语音 RMS 大致 0.01~0.3，压缩动态范围到 0...1 并做指数平滑
        // 增益调高：普通说话音量也能产生明显可见的波峰
        let raw = min(1, max(0, (rms - 0.004) * 8.0))
        smoothedLevel = smoothedLevel * 0.55 + raw * 0.45
        let level = CGFloat(smoothedLevel)
        DispatchQueue.main.async { [weak self] in
            self?.audioLevel = level
        }
    }

    /// 用户主动停止：只结束音频输入并等待最终识别结果，绝不当成识别失败。
    func stop() {
        guard isRecording else { return }
        stoppedManually = true
        engine.inputNode.removeTap(onBus: 0)
        tapInstalled = false
        engine.stop()
        bufferRequest?.endAudio()
        isRecording = false
        audioLevel = 0
        smoothedLevel = 0
        // 部分引擎不再返回 isFinal，超时兜底用已有文本收尾
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let strongSelf = self else { return }
            if strongSelf.recognitionTask?.state == .running {
                strongSelf.finishWithFinalText()
            }
        }
    }

    func cancel() {
        stoppedManually = true
        recognitionTask?.cancel()
        teardown()
        partialText = ""
    }

    private func finishWithFinalText() {
        let text = partialText
        teardown()
        onFinalResult?(text)
    }

    private func teardown() {
        if engine.isRunning {
            engine.stop()
        }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        bufferRequest = nil
        recognitionTask = nil
        isRecording = false
        audioLevel = 0
        smoothedLevel = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
