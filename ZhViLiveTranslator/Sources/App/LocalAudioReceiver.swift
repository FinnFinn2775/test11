import Foundation
import Network
import AVFoundation

final class LocalAudioReceiver: @unchecked Sendable {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.translator.udpreceiver")
    private let pcmFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    var onReceivePCMBuffer: ((AVAudioPCMBuffer) -> Void)?

    func start(port: UInt16 = 45678) {
        stop()
        do {
            let params = NWParameters.udp
            params.allowLocalEndpointReuse = true
            let nwPort = NWEndpoint.Port(rawValue: port)!
            listener = try NWListener(using: params, on: nwPort)

            listener?.newConnectionHandler = { [weak self] connection in
                connection.start(queue: self?.queue ?? .main)
                self?.receiveLoop(on: connection)
            }
            listener?.start(queue: queue)
        } catch {
            print("UDP Receiver error: \(error)")
        }
    }

    private func receiveLoop(on connection: NWConnection) {
        connection.receiveMessage { [weak self] data, _, _, error in
            guard let self else { return }
            if let data, !data.isEmpty, let buffer = self.makePCMBuffer(from: data) {
                self.onReceivePCMBuffer?(buffer)
            }
            if error == nil {
                self.receiveLoop(on: connection)
            }
        }
    }

    private func makePCMBuffer(from data: Data) -> AVAudioPCMBuffer? {
        let frameCount = UInt32(data.count / 2)
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: pcmFormat, frameCapacity: frameCount) else {
            return nil
        }
        buffer.frameLength = frameCount
        if let channelData = buffer.int16ChannelData {
            data.withUnsafeBytes { rawPtr in
                if let base = rawPtr.baseAddress {
                    memcpy(channelData[0], base, Int(frameCount) * 2)
                }
            }
        }
        return buffer
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }
}