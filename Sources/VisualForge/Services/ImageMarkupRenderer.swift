import AppKit
import CoreGraphics
import CoreText

enum ImageMarkupRenderer {
    static func pngData(image: NSImage, marks: [ImageMark]) throws -> Data {
        guard let sourceImage = cgImage(from: image) else {
            throw ForgeError.markupRenderingFailed
        }

        let width = sourceImage.width
        let height = sourceImage.height
        guard width > 0, height > 0,
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            throw ForgeError.markupRenderingFailed
        }

        let canvasSize = CGSize(width: width, height: height)
        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)
        context.interpolationQuality = .high
        context.draw(sourceImage, in: CGRect(origin: .zero, size: canvasSize))

        context.saveGState()
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)

        for mark in marks {
            draw(mark, in: context, canvasSize: canvasSize)
        }
        context.restoreGState()

        guard let renderedImage = context.makeImage() else {
            throw ForgeError.markupRenderingFailed
        }
        let representation = NSBitmapImageRep(cgImage: renderedImage)
        guard let data = representation.representation(using: .png, properties: [:]) else {
            throw ForgeError.markupRenderingFailed
        }
        return data
    }

    private static func cgImage(from image: NSImage) -> CGImage? {
        var proposedRect = CGRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil)
    }

    private static func draw(_ mark: ImageMark, in context: CGContext, canvasSize: CGSize) {
        guard let path = path(for: mark, canvasSize: canvasSize) else { return }
        let minimumDimension = min(canvasSize.width, canvasSize.height)
        let lineWidth = max(2, CGFloat(mark.lineWidthRatio) * minimumDimension)
        let color = CGColor(
            red: mark.color.red,
            green: mark.color.green,
            blue: mark.color.blue,
            alpha: 1
        )

        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.addPath(path)
        context.setStrokeColor(CGColor(gray: 0, alpha: 0.72))
        context.setLineWidth(lineWidth + max(2, lineWidth * 0.48))
        context.strokePath()
        context.addPath(path)
        context.setStrokeColor(color)
        context.setLineWidth(lineWidth)
        context.strokePath()

        if mark.tool == .freehand, mark.points.count == 1,
           let point = mark.points.first?.point(in: canvasSize) {
            context.setFillColor(color)
            context.fillEllipse(in: CGRect(
                x: point.x - lineWidth / 2,
                y: point.y - lineWidth / 2,
                width: lineWidth,
                height: lineWidth
            ))
        }

        if let number = mark.number {
            guard let labelPoint = ImageMarkupGeometry.labelPoint(for: mark, canvasSize: canvasSize) else { return }
            drawNumber(number, color: color, at: labelPoint, in: context, canvasSize: canvasSize)
        }
    }

    private static func path(for mark: ImageMark, canvasSize: CGSize) -> CGPath? {
        guard let first = mark.points.first?.point(in: canvasSize) else { return nil }
        let path = CGMutablePath()

        switch mark.tool {
        case .rectangle, .circle:
            guard let rect = ImageMarkupGeometry.shapeRect(for: mark, canvasSize: canvasSize) else { return nil }
            if mark.tool == .rectangle {
                path.addRect(rect)
            } else {
                path.addEllipse(in: rect)
            }
        case .freehand:
            path.move(to: first)
            for point in mark.points.dropFirst() {
                path.addLine(to: point.point(in: canvasSize))
            }
        case .select:
            return nil
        }
        return path
    }

    private static func drawNumber(
        _ number: Int,
        color: CGColor,
        at rawPoint: CGPoint,
        in context: CGContext,
        canvasSize: CGSize
    ) {
        let radius = max(10, min(canvasSize.width, canvasSize.height) * 0.018)
        let center = CGPoint(
            x: min(max(rawPoint.x, radius + 2), canvasSize.width - radius - 2),
            y: min(max(rawPoint.y, radius + 2), canvasSize.height - radius - 2)
        )
        let badgeRect = CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        )

        context.setFillColor(color)
        context.fillEllipse(in: badgeRect)
        context.setStrokeColor(CGColor(gray: 0, alpha: 0.82))
        context.setLineWidth(max(2, radius * 0.16))
        context.strokeEllipse(in: badgeRect)

        let fontSize = radius * 1.12
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: String(number), attributes: attributes)
        )
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        let textWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))

        context.saveGState()
        context.textMatrix = .identity
        context.translateBy(
            x: center.x - textWidth / 2,
            y: center.y + (ascent - descent) / 2
        )
        context.scaleBy(x: 1, y: -1)
        context.textPosition = .zero
        CTLineDraw(line, context)
        context.restoreGState()
    }
}
