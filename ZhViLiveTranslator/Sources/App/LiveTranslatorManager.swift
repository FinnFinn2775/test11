import Foundation
import AVFoundation
import Speech
import SwiftData

final class AudioBufferBridge: @unchecked Sendable {
    private let lock = NSLock()
    private var currentRequest: SFSpeechAudioBufferRecognitionRequest?

    func setRequest(_ request: SFSpeechAudioBufferRecognitionRequest?) {
        lock.lock()
        currentRequest = request
        lock.unlock()
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        currentRequest?.append(buffer)
        lock.unlock()
    }
}

@MainActor
@Observable
final class LiveTranslatorManager {
    var isListening = false
    var inputSource: AudioInputSource = .systemAudio
    var statusMessage = "Sẵn sàng nghe"
    var latencyMs = 0

    var liveChineseSentences: [String] = []
    var liveVietnameseSentences: [String] = []
    var interimChinese = ""
    var interimVietnamese = ""

    let pipManager = PiPSubtitleManager()
    private let audioEngine = AVAudioEngine()
    private let systemReceiver = LocalAudioReceiver()
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
    private let bufferBridge = AudioBufferBridge()
    private var recognitionTask: SFSpeechRecognitionTask?
    private var interimTask: Task<Void, Never>?
    private var modelContext: ModelContext?

    func attachContext(_ context: ModelContext) {
        self.modelContext = context
    }

    func toggleListening() {
        if isListening {
            stopListening()
        } else {
            Task { await requestPermissionsAndStart() }
        }
    }

    private func requestPermissionsAndStart() async {
        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard speechStatus == .authorized else {
            statusMessage = "Chưa cấp quyền Nhận diện giọng nói"
            return
        }

        if inputSource == .microphone {
            let micGranted = await AVAudioApplication.requestRecordPermission()
            guard micGranted else {
                statusMessage = "Chưa cấp quyền Micro"
                return
            }
        }

        startCapture()
    }

    private func startCapture() {
        do {
            let session = AVAudioSession.sharedInstance()
            if inputSource == .systemAudio {
                // Chế độ .playback + .mixWithOthers giúp giữ PiP chạy mà KHÔNG làm dừng video Bilibili
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            } else {
                try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
            }
            try session.setActive(true)

            let bridge = self.bufferBridge
            if inputSource == .systemAudio {
                systemReceiver.onReceivePCMBuffer = { buffer in
                    bridge.append(buffer)
                }
                systemReceiver.start()
                statusMessage = "Đang chờ luồng âm thanh Bilibili..."
            } else {
                let inputNode = audioEngine.inputNode
                let format = inputNode.outputFormat(forBus: 0)
                inputNode.removeTap(onBus: 0)
                inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                    bridge.append(buffer)
                }
                audioEngine.prepare()
                try audioEngine.start()
                statusMessage = "Đang nghe qua Micro ngoài..."
            }

            isListening = true
            startNewRecognitionCycle()
        } catch {
            statusMessage = "Lỗi âm thanh: \(error.localizedDescription)"
        }
    }

    private func startNewRecognitionCycle() {
        recognitionTask?.cancel()
        recognitionTask = nil

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        bufferBridge.setRequest(request)

        recognitionTask = speechRecognizer?.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            Task { @MainActor in
                if let result {
                    let text = result.bestTranscription.formattedString
                    if result.isFinal {
                        await self.commitSentence(text)
                        if self.isListening {
                            self.startNewRecognitionCycle()
                        }
                    } else {
                        self.handleInterimText(text)
                    }
                } else if error != nil, self.isListening {
                    if !self.interimChinese.isEmpty {
                        await self.commitSentence(self.interimChinese)
                    }
                    self.startNewRecognitionCycle()
                }
            }
        }
    }

    private func handleInterimText(_ text: String) {
        interimChinese = text
        pipManager.renderSubtitle(chinese: text, vietnamese: interimVietnamese)

        interimTask?.cancel()
        interimTask = Task {
            try? await Task.sleep(nanoseconds: 320_000_000)
            guard !Task.isCancelled, !interimChinese.isEmpty else { return }
            let start = Date()
            let vi = await ChineseNLPHelper.shared.translateZhToVi(text)
            if !Task.isCancelled && !interimChinese.isEmpty {
                self.latencyMs = Int(Date().timeIntervalSince(start) * 1000)
                self.interimVietnamese = vi
                self.pipManager.renderSubtitle(chinese: self.interimChinese, vietnamese: vi)
            }
        }
    }

    func commitSentence(_ zhText: String) async {
        let cleaned = zhText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        interimTask?.cancel()
        interimChinese = ""
        interimVietnamese = ""

        liveChineseSentences.append(cleaned)
        let idx = liveVietnameseSentences.count
        liveVietnameseSentences.append("...")

        let start = Date()
        let viText = await ChineseNLPHelper.shared.translateZhToVi(cleaned)
        latencyMs = Int(Date().timeIntervalSince(start) * 1000)

        if idx < liveVietnameseSentences.count {
            liveVietnameseSentences[idx] = viText
        }
        pipManager.renderSubtitle(chinese: cleaned, vietnamese: viText)

        let record = TranslationRecord(chineseText: cleaned, vietnameseText: viText)
        modelContext?.insert(record)
        try? modelContext?.save()
    }

    func stopListening() {
        isListening = false
        interimTask?.cancel()
        recognitionTask?.cancel()
        recognitionTask = nil
        bufferBridge.setRequest(nil)
        systemReceiver.stop()

        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        statusMessage = "Đã tạm dừng"
    }

    func clearCurrentScreen() {
        liveChineseSentences.removeAll()
        liveVietnameseSentences.removeAll()
        interimChinese = ""
        interimVietnamese = ""
    }
}