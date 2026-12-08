import Foundation
import AVKit
import AVFoundation
import UIKit
import SwiftUI

final class PiPSubtitleManager: NSObject, AVPictureInPictureSampleBufferPlaybackDelegate {
    let displayLayer = AVSampleBufferDisplayLayer()
    private var pipController: AVPictureInPictureController?
    private(set) var isPiPActive = false

    override init() {
        super.init()
        displayLayer.videoGravity = .resizeAspect
        setupPiP()
        renderSubtitle(chinese: "Sẵn sàng dịch Bilibili", vietnamese: "Bật Ghi màn hình chọn app Dịch để bắt tiếng")
    }

    private func setupPiP() {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }
        let contentSource = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: displayLayer,
            playbackDelegate: self
        )
        pipController = AVPictureInPictureController(contentSource: contentSource)
        pipController?.canStartPictureInPictureAutomaticallyFromInline = true
    }

    func togglePiP() {
        guard let pipController else { return }
        if pipController.isPictureInPictureActive {
            pipController.stopPictureInPicture()
            isPiPActive = false
        } else {
            renderSubtitle(chinese: "Đang chờ âm thanh...", vietnamese: "Mở Bilibili và phát video ngay bây giờ")
            pipController.startPictureInPicture()
            isPiPActive = true
        }
    }

    func renderSubtitle(chinese: String, vietnamese: String) {
        let size = CGSize(width: 720, height: 260)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            UIColor(red: 0.05, green: 0.08, blue: 0.15, alpha: 0.96).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let divider = UIBezierPath(rect: CGRect(x: 24, y: 128, width: size.width - 48, height: 2))
            UIColor.cyan.withAlphaComponent(0.6).setFill()
            divider.fill()

            let zhStyle = NSMutableParagraphStyle()
            zhStyle.lineBreakMode = .byTruncatingHead
            let zhAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 32, weight: .bold),
                .foregroundColor: UIColor(red: 0.98, green: 0.80, blue: 0.15, alpha: 1.0),
                .paragraphStyle: zhStyle
            ]
            let zhRect = CGRect(x: 24, y: 20, width: size.width - 48, height: 96)
            (chinese.isEmpty ? "..." : chinese).draw(in: zhRect, withAttributes: zhAttrs)

            let viStyle = NSMutableParagraphStyle()
            viStyle.lineBreakMode = .byTruncatingHead
            let viAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 30, weight: .semibold),
                .foregroundColor: UIColor.white,
                .paragraphStyle: viStyle
            ]
            let viRect = CGRect(x: 24, y: 142, width: size.width - 48, height: 100)
            (vietnamese.isEmpty ? "..." : vietnamese).draw(in: viRect, withAttributes: viAttrs)
        }

        if let sampleBuffer = createSampleBuffer(from: image) {
            displayLayer.sampleBufferRenderer.flush()
            displayLayer.sampleBufferRenderer.enqueue(sampleBuffer)
        }
    }

    private func createSampleBuffer(from image: UIImage) -> CMSampleBuffer? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height

        var pixelBuffer: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32ARGB, attrs as CFDictionary, &pixelBuffer)
        guard let pb = pixelBuffer else { return nil }

        CVPixelBufferLockBaseAddress(pb, [])
        if let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pb),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) {
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        CVPixelBufferUnlockBaseAddress(pb, [])

        var formatDesc: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pb, formatDescriptionOut: &formatDesc)
        guard let desc = formatDesc else { return nil }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 30),
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pb,
            formatDescription: desc,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        )
        return sampleBuffer
    }

    // MARK: - AVPictureInPictureSampleBufferPlaybackDelegate
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {}

    func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: CMTime(seconds: 3600, preferredTimescale: 600))
    }

    func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        false
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, skipByInterval skipInterval: CMTime, completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

struct PiPHostView: UIViewRepresentable {
    let displayLayer: AVSampleBufferDisplayLayer

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        displayLayer.frame = view.bounds
        view.layer.addSublayer(displayLayer)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        displayLayer.frame = uiView.bounds
    }
}