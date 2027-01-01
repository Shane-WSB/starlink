import AVFoundation
import CoreImage
import UIKit

// A single renderer keeps the settings preview and the silent video in sync.
enum CompactDashboard {
    private static let previewContext = CIContext()
    static func preview(_ reading: Connection?, style: DashboardStyle) -> UIImage? {
        guard let buffer = frame(reading, style: style) else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        guard let output = previewContext.createCGImage(image, from: image.extent) else { return nil }
        return UIImage(cgImage: output)
    }

    static func frame(_ reading: Connection?, style: DashboardStyle, notice: OutageNotice? = nil) -> CVPixelBuffer?
    {
        let width = style.layout.width
        let height = style.layout.height
        var buffer: CVPixelBuffer?
        let attrs =
            [
                kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
                kCVPixelBufferCGImageCompatibilityKey: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            ] as CFDictionary
        guard
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attrs, &buffer) == kCVReturnSuccess,
            let buffer
        else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        let drawn = draw(buffer, reading, style: style, notice: notice)
        CVPixelBufferUnlockBaseAddress(buffer, [])
        guard drawn else { return nil }
        return buffer
    }

    // Short silent clips let the system video player own the floating window.
    // Render two seconds at a time, without a web server or an audio track.
    static func clip(_ reading: Connection?, style: DashboardStyle, notice: OutageNotice?, at url: URL)
        async throws
    {
        let width = style.layout.width
        let height = style.layout.height
        guard let buffer = frame(reading, style: style, notice: notice) else { throw DishError.unavailable }
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAllowFrameReorderingKey: false, AVVideoAverageBitRateKey: 600000,
            ],
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? DishError.unavailable }
        writer.startSession(atSourceTime: .zero)
        for i in 0..<4 {
            for _ in 0..<150 {
                if input.isReadyForMoreMediaData || writer.status != .writing { break }
                try await Task.sleep(for: .milliseconds(5))
            }
            guard writer.status == .writing && input.isReadyForMoreMediaData else {
                let error = writer.error
                if writer.status == .writing { writer.cancelWriting() }
                throw error ?? DishError.unavailable
            }
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(i), timescale: 2)) else {
                writer.cancelWriting()
                throw DishError.unavailable
            }
        }
        writer.endSession(atSourceTime: CMTime(value: 2, timescale: 1))
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? DishError.unavailable }
    }

    private static func draw(
        _ buffer: CVPixelBuffer, _ reading: Connection?, style: DashboardStyle, notice: OutageNotice?
    ) -> Bool {
        let width = style.layout.width
        let height = style.layout.height
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard
            let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info)
        else { return false }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }
        let w = CGFloat(width)
        let h = CGFloat(height)
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        let columns = style.layout == .grid ? 2 : 1
        let cw = w / CGFloat(columns)
        let ch = h / CGFloat(4 / columns)
        context.setFillColor(UIColor.black.cgColor)
        context.fill(rect)
        if style.appearance != .solid {
            glass(context, rect, blue: style.appearance == .blue)
        }
        context.setFillColor(UIColor.white.withAlphaComponent(0.26).cgColor)
        for row in 1..<(4 / columns) {
            context.fill(CGRect(x: 26, y: CGFloat(row) * ch - 1, width: w - 52, height: 2))
        }
        if columns == 2 { context.fill(CGRect(x: w / 2 - 1, y: 24, width: 2, height: h - 48)) }

        func cell(_ index: Int, _ name: String, _ value: Double?, _ unit: String, _ color: UIColor) {
            let inset: CGFloat = columns == 1 ? 36 : 30
            let x = CGFloat(index % columns) * cw + inset
            let center = (CGFloat(index / columns) + 0.5) * ch
            let points = style.textSize.points
            let titleFont = UIFont.systemFont(ofSize: points.title, weight: .semibold)
            let title: [NSAttributedString.Key: Any] = [
                .font: titleFont, .foregroundColor: style.color ? color : UIColor.white,
            ]
            let label = name as NSString
            let number = (value.map { fixed($0, $0 >= 100 ? 0 : $0 < 1 && $0 > 0 ? 2 : 1) } ?? "–") as NSString
            let suffix = unit as NSString
            let unitFont = UIFont.systemFont(ofSize: points.unit, weight: .medium)
            let units: [NSAttributedString.Key: Any] = [
                .font: unitFont, .foregroundColor: UIColor(white: 0.91, alpha: 1),
            ]
            // The wide video leaves more horizontal room for tvOS's PiP menu.
            // Retain the four stacked metrics, placing each reading beside its label.
            if style.layout == .wide {
                let unitX = w - inset - (("Mbps" as NSString).size(withAttributes: units).width)
                let right = unitX - 14
                let available = right - inset - label.size(withAttributes: title).width - 22
                let size = points.number * 0.80
                let digits = UIFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
                let font = digits.withSize(
                    min(size, size * available / number.size(withAttributes: [.font: digits]).width))
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white]
                let baseline = center + font.capHeight / 2
                label.draw(
                    at: CGPoint(x: inset, y: center + titleFont.capHeight / 2 - titleFont.ascender),
                    withAttributes: title)
                number.draw(
                    at: CGPoint(
                        x: right - number.size(withAttributes: attributes).width, y: baseline - font.ascender),
                    withAttributes: attributes)
                suffix.draw(at: CGPoint(x: unitX, y: baseline - unitFont.ascender), withAttributes: units)
                return
            }
            let room = cw - 2 * inset - suffix.size(withAttributes: units).width - 10
            let size: CGFloat = points.number
            let digits = UIFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
            let font = digits.withSize(min(size, size * room / number.size(withAttributes: [.font: digits]).width))
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white]
            let top = center - (titleFont.capHeight + digits.capHeight + 21) / 2
            let baseline = top + titleFont.capHeight + 21 + digits.capHeight
            label.draw(at: CGPoint(x: x, y: top + titleFont.capHeight - titleFont.ascender), withAttributes: title)
            number.draw(at: CGPoint(x: x, y: baseline - font.ascender), withAttributes: attributes)
            suffix.draw(
                at: CGPoint(
                    x: x + number.size(withAttributes: attributes).width + 10, y: baseline - unitFont.ascender),
                withAttributes: units)
        }
        cell(0, "Download", reading?.download, "Mbps", UIColor(red: 0.38, green: 0.89, blue: 1, alpha: 1))
        cell(1, "Upload", reading?.upload, "Mbps", UIColor(red: 0.81, green: 0.72, blue: 1, alpha: 1))
        cell(2, "Latency", reading?.latency, "ms", UIColor(red: 0.43, green: 1, blue: 0.76, alpha: 1))
        cell(3, "Packet loss", reading?.loss, "%", UIColor(red: 1, green: 0.78, blue: 0.51, alpha: 1))
        if let notice {
            let color = notice == .restored ? UIColor.systemGreen : UIColor.systemOrange
            context.setStrokeColor(color.cgColor)
            context.setLineWidth(14)
            context.addPath(
                UIBezierPath(roundedRect: rect.insetBy(dx: 9, dy: 9), cornerRadius: min(w, h) * 0.09).cgPath)
            context.strokePath()
        }
        return true
    }

    // tvOS composites the opaque movie itself. Draw the highlights into the
    // video without reading or capturing any content behind the PiP window.
    private static func glass(_ ctx: CGContext, _ rect: CGRect, blue: Bool) {
        let w = rect.width
        let h = rect.height
        let space = CGColorSpaceCreateDeviceRGB()
        func wash(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: UIColor) {
            guard
                let gradient = CGGradient(
                    colorsSpace: space, colors: [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray,
                    locations: nil)
            else { return }
            let point = CGPoint(x: x * w, y: y * h)
            ctx.drawRadialGradient(
                gradient, startCenter: point, startRadius: 0, endCenter: point, endRadius: radius, options: [])
        }
        if blue {
            ctx.setFillColor(UIColor(red: 0.095, green: 0.22, blue: 0.36, alpha: 1).cgColor)
            ctx.fill(rect)
            wash(0, 0, w * 0.92, UIColor(red: 0.29, green: 0.66, blue: 0.90, alpha: 0.68))
            wash(1.07, 0.53, w * 0.95, UIColor(red: 0.36, green: 0.43, blue: 0.92, alpha: 0.66))
            wash(0.2, 1.15, w * 0.84, UIColor(red: 0.10, green: 0.64, blue: 0.81, alpha: 0.55))
        } else {
            // Achromatic glass keeps a neutral background even with colored labels.
            ctx.setFillColor(UIColor(white: 0.19, alpha: 1).cgColor)
            ctx.fill(rect)
            wash(0.05, -0.04, w * 1.05, UIColor(white: 0.64, alpha: 0.65))
            wash(1.08, 0.58, w * 0.85, UIColor(white: 0.54, alpha: 0.56))
            wash(0.21, 1.09, w * 0.82, UIColor(white: 0.57, alpha: 0.52))
        }
        let radius = min(w, h) * 0.085
        for (inset, lineWidth, alpha) in [(2.5, 4.0, 0.4), (7.0, 6.0, 0.07)] {
            let rim = UIBezierPath(roundedRect: rect.insetBy(dx: inset, dy: inset), cornerRadius: radius - inset)
            ctx.saveGState()
            ctx.addPath(rim.cgPath)
            ctx.setLineWidth(lineWidth)
            ctx.replacePathWithStrokedPath()
            ctx.clip()
            let stops = [alpha, 0.075, 0.26, 0.08, alpha].map { UIColor.white.withAlphaComponent($0).cgColor }
            if let gradient = CGGradient(colorsSpace: space, colors: stops as CFArray, locations: nil) {
                ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: w, y: h), options: [])
            }
            ctx.restoreGState()
        }
    }
}
