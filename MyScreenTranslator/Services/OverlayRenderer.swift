import Foundation
import UIKit
import CoreGraphics

struct SampledBackground {
    let color: UIColor
    let hex: String
    let isDark: Bool
    let luminance: CGFloat
}

enum OverlayRenderer {

    /// Samples the median local background color around a speech bubble rect to paint over original English cleanly.
    static func sampleBackground(in cgImage: CGImage, around rect: CGRect) -> SampledBackground {
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else {
            return SampledBackground(color: .white, hex: "#FFFFFF", isDark: false, luminance: 1.0)
        }

        // Render a small 8-bit RGBA copy only for fast pixel sampling around the bubble ring.
        // We sample directly from a full bitmap data buffer once per image via `sampleBackgrounds`.
        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width
        var pixelData = [UInt8](repeating: 0, count: bytesPerRow * height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixelData,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            return SampledBackground(color: .white, hex: "#FFFFFF", isDark: false, luminance: 1.0)
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        return sampleFromBuffer(pixelData, width: width, height: height, bytesPerRow: bytesPerRow, around: rect)
    }

    private static func sampleFromBuffer(
        _ buffer: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int,
        around rect: CGRect
    ) -> SampledBackground {
        let pad = max(4.0, min(14.0, rect.height * 0.14))
        let outer = rect.insetBy(dx: -pad, dy: -pad).intersection(CGRect(x: 0, y: 0, width: width, height: height))

        var rs: [Int] = []
        var gs: [Int] = []
        var bs: [Int] = []
        rs.reserveCapacity(120)
        gs.reserveCapacity(120)
        bs.reserveCapacity(120)

        func addPixel(x: Int, y: Int) {
            guard x >= 0, x < width, y >= 0, y < height else { return }
            let idx = y * bytesPerRow + x * 4
            rs.append(Int(buffer[idx]))
            gs.append(Int(buffer[idx + 1]))
            bs.append(Int(buffer[idx + 2]))
        }

        let minX = Int(outer.minX)
        let maxX = min(width - 1, Int(outer.maxX))
        let minY = Int(outer.minY)
        let maxY = min(height - 1, Int(outer.maxY))

        let stepX = max(1, (maxX - minX) / 24)
        let stepY = max(1, (maxY - minY) / 18)

        // Sample top and bottom rings
        if maxX > minX {
            for x in stride(from: minX, through: maxX, by: stepX) {
                addPixel(x: x, y: minY)
                addPixel(x: x, y: maxY)
            }
        }
        // Sample left and right rings
        if maxY > minY {
            for y in stride(from: minY, through: maxY, by: stepY) {
                addPixel(x: minX, y: y)
                addPixel(x: maxX, y: y)
            }
        }

        // Fallback: interior corners
        if rs.isEmpty {
            addPixel(x: Int(rect.midX), y: Int(rect.midY))
        }

        // Compute median RGB (resilient to dark comic ink borders!)
        rs.sort()
        gs.sort()
        bs.sort()
        let mid = rs.count / 2
        var r = CGFloat(rs[mid]) / 255.0
        var g = CGFloat(gs[mid]) / 255.0
        var b = CGFloat(bs[mid]) / 255.0

        var luma = 0.2126 * r + 0.7152 * g + 0.0722 * b

        // Snap near-white speech bubbles to crisp white so patches look seamless.
        if luma > 0.86 && abs(r - g) < 0.08 && abs(g - b) < 0.08 {
            r = 1.0; g = 1.0; b = 1.0
            luma = 1.0
        } else if luma < 0.14 {
            r = max(r, 0.04); g = max(g, 0.04); b = max(b, 0.05)
        }

        let isDark = luma < 0.46
        let hex = String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
        return SampledBackground(
            color: UIColor(red: r, green: g, blue: b, alpha: 1.0),
            hex: hex,
            isDark: isDark,
            luminance: luma
        )
    }

    /// Renders Vietnamese translations cleanly over the original comic page image.
    static func render(
        baseImage: UIImage,
        bubbles: [SpeechBubble],
        translations: [String],
        style: OverlayStyle,
        fontScale: Double,
        bubblePadding: Double,
        showBubbleBorder: Bool,
        upperCaseComicText: Bool
    ) -> (image: UIImage, translatedBubbles: [TranslatedBubble]) {
        guard let cgImage = baseImage.cgImage else {
            return (baseImage, [])
        }

        let imgWidth = cgImage.width
        let imgHeight = cgImage.height
        let imageBounds = CGRect(x: 0, y: 0, width: imgWidth, height: imgHeight)

        // Build single pixel buffer for fast median background sampling across all bubbles.
        let bytesPerRow = imgWidth * 4
        var pixelBuffer = [UInt8](repeating: 0, count: bytesPerRow * imgHeight)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var hasBuffer = false
        if let sampleCtx = CGContext(
            data: &pixelBuffer,
            width: imgWidth,
            height: imgHeight,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) {
            sampleCtx.draw(cgImage, in: imageBounds)
            hasBuffer = true
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: imageBounds.size, format: format)

        var outBubbles: [TranslatedBubble] = []
        outBubbles.reserveCapacity(bubbles.count)

        let outputImage = renderer.image { rendererCtx in
            let cgCtx = rendererCtx.cgContext
            baseImage.draw(in: imageBounds)

            for (index, bubble) in bubbles.enumerated() {
                let rawTranslated = index < translations.count ? translations[index] : bubble.originalText
                let displayText = upperCaseComicText ? rawTranslated.uppercased() : rawTranslated
                let avgLineH = bubble.lines.map(\.lineHeight).reduce(0, +) / CGFloat(max(1, bubble.lines.count))

                let sampled: SampledBackground = hasBuffer
                    ? sampleFromBuffer(pixelBuffer, width: imgWidth, height: imgHeight, bytesPerRow: bytesPerRow, around: bubble.unionRect)
                    : SampledBackground(color: .white, hex: "#FFFFFF", isDark: false, luminance: 1.0)

                // Compute padded cover rect (clamped inside image bounds).
                let padBase = min(max(avgLineH * 0.30, 6.0), 22.0) * CGFloat(max(0.4, min(2.0, bubblePadding)))
                let padX = padBase * 1.15
                let padY = padBase * 0.90
                let patchRect = bubble.unionRect
                    .insetBy(dx: -padX, dy: -padY)
                    .intersection(imageBounds)

                let (fillColor, textColor, strokeColor) = resolveColors(style: style, sampled: sampled)

                // Draw rounded background patch covering original English text.
                let cornerRadius = min(patchRect.width, patchRect.height) * 0.16
                let clampedRadius = min(cornerRadius, 24.0)
                let path = UIBezierPath(roundedRect: patchRect, cornerRadius: clampedRadius)

                cgCtx.saveGState()
                fillColor.setFill()
                path.fill()

                if showBubbleBorder {
                    let borderColor = sampled.isDark ? UIColor.white.withAlphaComponent(0.45) : UIColor.systemIndigo.withAlphaComponent(0.55)
                    borderColor.setStroke()
                    path.lineWidth = max(1.5, min(3.0, CGFloat(imgWidth) / 480.0))
                    path.stroke()
                }
                cgCtx.restoreGState()

                // Slightly inset text drawing rect inside the patch.
                let textInsetX = max(3.0, patchRect.width * 0.05)
                let textInsetY = max(2.0, patchRect.height * 0.04)
                let textRect = patchRect.insetBy(dx: textInsetX, dy: textInsetY)

                drawAutoFittedText(
                    displayText,
                    in: textRect,
                    preferredLineHeight: avgLineH,
                    fontScale: CGFloat(max(0.7, min(1.4, fontScale))),
                    textColor: textColor,
                    strokeColor: strokeColor,
                    isBold: upperCaseComicText || avgLineH > 34
                )

                outBubbles.append(TranslatedBubble(
                    id: bubble.id,
                    rect: patchRect,
                    originalText: bubble.originalText,
                    translatedText: rawTranslated,
                    backgroundHex: sampled.hex,
                    isDarkBackground: style == .crispDark ? true : (style == .crispWhite ? false : sampled.isDark)
                ))
            }
        }

        return (outputImage, outBubbles)
    }

    /// Convenience re-render from stored TranslatedBubble records (e.g. after editing a bubble or changing style).
    static func rerender(
        baseImage: UIImage,
        translatedBubbles: [TranslatedBubble],
        style: OverlayStyle,
        fontScale: Double,
        showBubbleBorder: Bool,
        upperCaseComicText: Bool
    ) -> UIImage {
        guard baseImage.cgImage != nil else { return baseImage }
        let imageBounds = CGRect(origin: .zero, size: baseImage.size)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: imageBounds.size, format: format)

        return renderer.image { rendererCtx in
            let cgCtx = rendererCtx.cgContext
            baseImage.draw(in: imageBounds)

            for bubble in translatedBubbles {
                let patchRect = bubble.rect.cgRect.intersection(imageBounds)
                guard patchRect.width > 4, patchRect.height > 4 else { continue }

                let sampledColor = UIColor(hex: bubble.backgroundHex) ?? (bubble.isDarkBackground ? .black : .white)
                let sampled = SampledBackground(
                    color: sampledColor,
                    hex: bubble.backgroundHex,
                    isDark: bubble.isDarkBackground,
                    luminance: bubble.isDarkBackground ? 0.1 : 0.9
                )
                let (fillColor, textColor, strokeColor) = resolveColors(style: style, sampled: sampled)

                let cornerRadius = min(min(patchRect.width, patchRect.height) * 0.16, 24.0)
                let path = UIBezierPath(roundedRect: patchRect, cornerRadius: cornerRadius)

                cgCtx.saveGState()
                fillColor.setFill()
                path.fill()
                if showBubbleBorder {
                    let borderColor = sampled.isDark ? UIColor.white.withAlphaComponent(0.45) : UIColor.systemIndigo.withAlphaComponent(0.55)
                    borderColor.setStroke()
                    path.lineWidth = max(1.5, min(3.0, imageBounds.width / 480.0))
                    path.stroke()
                }
                cgCtx.restoreGState()

                let textRect = patchRect.insetBy(
                    dx: max(3.0, patchRect.width * 0.05),
                    dy: max(2.0, patchRect.height * 0.04)
                )
                let displayText = upperCaseComicText ? bubble.translatedText.uppercased() : bubble.translatedText

                drawAutoFittedText(
                    displayText,
                    in: textRect,
                    preferredLineHeight: min(patchRect.height * 0.45, 34),
                    fontScale: CGFloat(max(0.7, min(1.4, fontScale))),
                    textColor: textColor,
                    strokeColor: strokeColor,
                    isBold: upperCaseComicText
                )
            }
        }
    }

    private static func resolveColors(style: OverlayStyle, sampled: SampledBackground) -> (fill: UIColor, text: UIColor, stroke: UIColor?) {
        switch style {
        case .adaptiveBubble:
            if sampled.isDark {
                return (sampled.color.withAlphaComponent(0.96), .white, nil)
            } else {
                return (sampled.color.withAlphaComponent(0.97), UIColor(red: 0.08, green: 0.08, blue: 0.11, alpha: 1.0), nil)
            }
        case .crispWhite:
            return (UIColor.white.withAlphaComponent(0.97), UIColor(red: 0.07, green: 0.07, blue: 0.10, alpha: 1.0), nil)
        case .crispDark:
            return (UIColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 0.94), .white, nil)
        case .translucent:
            if sampled.isDark {
                return (UIColor.black.withAlphaComponent(0.68), .white, UIColor.black.withAlphaComponent(0.85))
            } else {
                return (UIColor.white.withAlphaComponent(0.82), UIColor(red: 0.06, green: 0.06, blue: 0.09, alpha: 1.0), UIColor.white.withAlphaComponent(0.85))
            }
        }
    }

    private static func drawAutoFittedText(
        _ text: String,
        in rect: CGRect,
        preferredLineHeight: CGFloat,
        fontScale: CGFloat,
        textColor: UIColor,
        strokeColor: UIColor?,
        isBold: Bool
    ) {
        guard rect.width > 6, rect.height > 6, !text.isEmpty else { return }

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineHeightMultiple = 1.04

        let minFont: CGFloat = 8.0
        let maxFont: CGFloat = max(minFont + 2, min(rect.height * 0.92, max(preferredLineHeight * 1.18, 22.0) * 1.45))

        func makeFont(size: CGFloat) -> UIFont {
            let weight: UIFont.Weight = isBold ? .bold : .semibold
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            if let rounded = base.fontDescriptor.withDesign(.rounded) {
                return UIFont(descriptor: rounded, size: size)
            }
            return base
        }

        func measureHeight(fontSize: CGFloat) -> CGSize {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: makeFont(size: fontSize),
                .paragraphStyle: paragraph
            ]
            let bounding = (text as NSString).boundingRect(
                with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attrs,
                context: nil
            )
            return bounding.size
        }

        // Binary search the largest font size that fits inside `rect`.
        var low = minFont
        var high = maxFont
        var bestSize = minFont
        for _ in 0..<12 {
            let mid = (low + high) * 0.5
            let sz = measureHeight(fontSize: mid)
            if sz.height <= rect.height && sz.width <= rect.width + 1.5 {
                bestSize = mid
                low = mid
            } else {
                high = mid
            }
        }

        // Apply user font scale while clamping so text never spills outside the bubble.
        var finalSize = max(minFont, min(maxFont, bestSize * fontScale))
        var measured = measureHeight(fontSize: finalSize)
        while finalSize > minFont && measured.height > rect.height {
            finalSize -= 1.0
            measured = measureHeight(fontSize: finalSize)
        }

        let drawY = rect.minY + max(0, (rect.height - measured.height) * 0.5)
        let drawRect = CGRect(x: rect.minX, y: drawY, width: rect.width, height: min(rect.height, measured.height + 2))

        if let strokeColor = strokeColor {
            let strokeAttrs: [NSAttributedString.Key: Any] = [
                .font: makeFont(size: finalSize),
                .paragraphStyle: paragraph,
                .strokeColor: strokeColor,
                .strokeWidth: 4.0
            ]
            (text as NSString).draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: strokeAttrs, context: nil)
        }

        let attrs: [NSAttributedString.Key: Any] = [
            .font: makeFont(size: finalSize),
            .paragraphStyle: paragraph,
            .foregroundColor: textColor
        ]
        (text as NSString).draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil)
    }
}

extension UIColor {
    convenience init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        let r = CGFloat((value & 0xFF0000) >> 16) / 255.0
        let g = CGFloat((value & 0x00FF00) >> 8) / 255.0
        let b = CGFloat(value & 0x0000FF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}
