import ReplayKit
import AVFoundation
import Network

final class SampleHandler: RPBroadcastSampleHandler {
    private var udpConnection: NWConnection?
    private let sendQueue = DispatchQueue(label: "com.translator.udpsender")
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    private var converter: AVAudioConverter?
    private var lastInputFormat: AVAudioFormat?

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        let endpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: 45678)
        udpConnection = NWConnection(to: endpoint, using: .udp)
        udpConnection?.start(queue: sendQueue)
    }

    override func broadcastFinished() {
        udpConnection?.cancel()
        udpConnection = nil
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        // Chỉ lấy âm thanh phát ra từ ứng dụng (Bilibili/Douyin), bỏ qua hình ảnh màn hình để tiết kiệm pin
        guard sampleBufferType == .audioApp,
              let formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer) else {
            return
        }

        let inputFormat = AVAudioFormat(cmAudioFormatDescription: formatDesc)
        let frameCount = CMSampleBufferGetNumSamples(sampleBuffer)
        guard frameCount > 0,
              let inputBuffer = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: AVAudioFrameCount(frameCount)) else {
            return
        }
        inputBuffer.frameLength = AVAudioFrameCount(frameCount)

        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(frameCount),
            into: inputBuffer.mutableAudioBufferList
        )
        guard status == noErr else { return }

        if converter == nil || lastInputFormat != inputFormat {
            converter = AVAudioConverter(from: inputFormat, to: targetFormat)
            lastInputFormat = inputFormat
        }
        guard let converter else { return }

        let ratio = targetFormat.sampleRate / inputFormat.sampleRate
        let outCapacity = AVAudioFrameCount(Double(frameCount) * ratio) + 16
        guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outCapacity) else {
            return
        }

        var error: NSError?
        var consumed = false
        converter.convert(to: outputBuffer, error: &error) { _, outStatus in
            if consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return inputBuffer
        }

        if error == nil, outputBuffer.frameLength > 0, let channelData = outputBuffer.int16ChannelData {
            let byteCount = Int(outputBuffer.frameLength) * 2
            let data = Data(bytes: channelData[0], count: byteCount)
            udpConnection?.send(content: data, completion: .idempotent)
        }
    }
}