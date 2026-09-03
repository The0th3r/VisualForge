import CoreGraphics
import Foundation

enum ImageMarkupTool: String, CaseIterable, Identifiable, Sendable {
    case select
    case rectangle
    case circle
    case freehand

    var id: String { rawValue }

    var title: String {
        switch self {
        case .select: "Select & Transform"
        case .rectangle: "Rectangle"
        case .circle: "Circle"
        case .freehand: "Freehand"
        }
    }

    var symbol: String {
        switch self {
        case .select: "arrow.up.left.and.arrow.down.right"
        case .rectangle: "rectangle"
        case .circle: "circle"
        case .freehand: "pencil.tip"
        }
    }
}

struct MarkupPaletteColor: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let red: Double
    let green: Double
    let blue: Double

    static let palette: [MarkupPaletteColor] = [
        .init(id: "ember", title: "Ember", red: 1.00, green: 0.30, blue: 0.00),
        .init(id: "gold", title: "Gold", red: 1.00, green: 0.78, blue: 0.00),
        .init(id: "red", title: "Red", red: 1.00, green: 0.13, blue: 0.20),
        .init(id: "violet", title: "Violet", red: 0.58, green: 0.28, blue: 1.00),
        .init(id: "blue", title: "Electric blue", red: 0.02, green: 0.52, blue: 1.00),
        .init(id: "cyan", title: "Cyan", red: 0.00, green: 0.90, blue: 1.00),
        .init(id: "green", title: "Green", red: 0.15, green: 0.88, blue: 0.47),
        .init(id: "white", title: "White", red: 1.00, green: 1.00, blue: 1.00)
    ]
}

struct NormalizedMarkupPoint: Equatable, Sendable {
    var x: Double
    var y: Double

    init(x: Double, y: Double) {
        self.x = min(max(x, 0), 1)
        self.y = min(max(y, 0), 1)
    }

    func point(in size: CGSize) -> CGPoint {
        CGPoint(x: x * size.width, y: y * size.height)
    }
}

struct ImageMark: Identifiable, Equatable, Sendable {
    let id: UUID
    let tool: ImageMarkupTool
    var points: [NormalizedMarkupPoint]
    let color: MarkupPaletteColor
    let lineWidthRatio: Double
    let number: Int?

    init(
        id: UUID = UUID(),
        tool: ImageMarkupTool,
        points: [NormalizedMarkupPoint],
        color: MarkupPaletteColor,
        lineWidthRatio: Double,
        number: Int?
    ) {
        self.id = id
        self.tool = tool
        self.points = points
        self.color = color
        self.lineWidthRatio = lineWidthRatio
        self.number = number
    }

    var isMeaningful: Bool {
        switch tool {
        case .select:
            return false
        case .freehand:
            return !points.isEmpty
        case .rectangle, .circle:
            guard points.count >= 2 else { return false }
            return abs(points[0].x - points[1].x) >= 0.004
                || abs(points[0].y - points[1].y) >= 0.004
        }
    }
}

enum MarkupResizeHandle: CaseIterable, Equatable, Sendable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
}

enum ImageMarkupGeometry {
    static func aspectFitRect(imageSize: CGSize, in bounds: CGRect) -> CGRect {
        guard imageSize.width > 0,
              imageSize.height > 0,
              bounds.width > 0,
              bounds.height > 0 else { return .zero }

        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: bounds.midX - size.width / 2,
            y: bounds.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    static func normalizedPoint(_ point: CGPoint, in size: CGSize) -> NormalizedMarkupPoint {
        guard size.width > 0, size.height > 0 else {
            return NormalizedMarkupPoint(x: 0, y: 0)
        }
        return NormalizedMarkupPoint(
            x: point.x / size.width,
            y: point.y / size.height
        )
    }

    static func shapeRect(for mark: ImageMark, canvasSize: CGSize) -> CGRect? {
        guard mark.tool == .rectangle || mark.tool == .circle,
              let first = mark.points.first?.point(in: canvasSize),
              let last = mark.points.last?.point(in: canvasSize) else { return nil }

        if mark.tool == .rectangle {
            return CGRect(
                x: min(first.x, last.x),
                y: min(first.y, last.y),
                width: abs(last.x - first.x),
                height: abs(last.y - first.y)
            )
        }

        let requestedRadius = hypot(last.x - first.x, last.y - first.y)
        let availableRadius = min(first.x, first.y, canvasSize.width - first.x, canvasSize.height - first.y)
        let radius = min(requestedRadius, max(0, availableRadius))
        return CGRect(
            x: first.x - radius,
            y: first.y - radius,
            width: radius * 2,
            height: radius * 2
        )
    }

    static func labelPoint(for mark: ImageMark, canvasSize: CGSize) -> CGPoint? {
        switch mark.tool {
        case .rectangle, .circle:
            return shapeRect(for: mark, canvasSize: canvasSize)?.origin
        case .freehand:
            return mark.points.first?.point(in: canvasSize)
        case .select:
            return nil
        }
    }

    static func bounds(for mark: ImageMark, canvasSize: CGSize) -> CGRect? {
        switch mark.tool {
        case .rectangle, .circle:
            return shapeRect(for: mark, canvasSize: canvasSize)
        case .freehand:
            let points = mark.points.map { $0.point(in: canvasSize) }
            guard let first = points.first else { return nil }
            var minX = first.x
            var maxX = first.x
            var minY = first.y
            var maxY = first.y
            for point in points.dropFirst() {
                minX = min(minX, point.x)
                maxX = max(maxX, point.x)
                minY = min(minY, point.y)
                maxY = max(maxY, point.y)
            }
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        case .select:
            return nil
        }
    }

    static func handlePoint(
        _ handle: MarkupResizeHandle,
        for mark: ImageMark,
        canvasSize: CGSize
    ) -> CGPoint? {
        guard let bounds = bounds(for: mark, canvasSize: canvasSize) else { return nil }
        switch handle {
        case .topLeft:
            return CGPoint(x: bounds.minX, y: bounds.minY)
        case .topRight:
            return CGPoint(x: bounds.maxX, y: bounds.minY)
        case .bottomLeft:
            return CGPoint(x: bounds.minX, y: bounds.maxY)
        case .bottomRight:
            return CGPoint(x: bounds.maxX, y: bounds.maxY)
        }
    }

    static func resizeHandle(
        at point: CGPoint,
        for mark: ImageMark,
        canvasSize: CGSize,
        tolerance: CGFloat = 11
    ) -> MarkupResizeHandle? {
        MarkupResizeHandle.allCases.first { handle in
            guard let handlePoint = handlePoint(handle, for: mark, canvasSize: canvasSize) else {
                return false
            }
            return hypot(point.x - handlePoint.x, point.y - handlePoint.y) <= tolerance
        }
    }

    static func contains(
        _ point: CGPoint,
        in mark: ImageMark,
        canvasSize: CGSize,
        tolerance: CGFloat = 10
    ) -> Bool {
        let lineTolerance = max(
            tolerance,
            CGFloat(mark.lineWidthRatio) * min(canvasSize.width, canvasSize.height) / 2 + 5
        )

        if let labelPoint = labelPoint(for: mark, canvasSize: canvasSize),
           hypot(point.x - labelPoint.x, point.y - labelPoint.y) <= max(13, lineTolerance) {
            return true
        }

        switch mark.tool {
        case .rectangle:
            guard let bounds = shapeRect(for: mark, canvasSize: canvasSize) else { return false }
            return bounds.insetBy(dx: -lineTolerance, dy: -lineTolerance).contains(point)
        case .circle:
            guard let bounds = shapeRect(for: mark, canvasSize: canvasSize) else { return false }
            let radiusX = bounds.width / 2 + lineTolerance
            let radiusY = bounds.height / 2 + lineTolerance
            guard radiusX > 0, radiusY > 0 else { return false }
            let dx = (point.x - bounds.midX) / radiusX
            let dy = (point.y - bounds.midY) / radiusY
            return dx * dx + dy * dy <= 1
        case .freehand:
            let points = mark.points.map { $0.point(in: canvasSize) }
            guard let first = points.first else { return false }
            if points.count == 1 {
                return hypot(point.x - first.x, point.y - first.y) <= lineTolerance
            }
            return zip(points, points.dropFirst()).contains { start, end in
                distance(from: point, toSegmentFrom: start, to: end) <= lineTolerance
            }
        case .select:
            return false
        }
    }

    static func translated(
        _ mark: ImageMark,
        by translation: CGSize,
        canvasSize: CGSize
    ) -> ImageMark {
        guard canvasSize.width > 0,
              canvasSize.height > 0,
              let bounds = bounds(for: mark, canvasSize: canvasSize) else { return mark }

        let dx = min(max(translation.width, -bounds.minX), canvasSize.width - bounds.maxX)
        let dy = min(max(translation.height, -bounds.minY), canvasSize.height - bounds.maxY)
        var translated = mark
        translated.points = mark.points.map { normalized in
            let point = normalized.point(in: canvasSize)
            return normalizedPoint(
                CGPoint(x: point.x + dx, y: point.y + dy),
                in: canvasSize
            )
        }
        return translated
    }

    static func resized(
        _ mark: ImageMark,
        using handle: MarkupResizeHandle,
        to target: CGPoint,
        canvasSize: CGSize,
        minimumDimension: CGFloat = 10
    ) -> ImageMark {
        guard canvasSize.width > 0,
              canvasSize.height > 0,
              mark.tool != .select,
              let originalBounds = bounds(for: mark, canvasSize: canvasSize) else { return mark }

        let fixed = oppositeCorner(of: handle, in: originalBounds)
        let horizontalDirection: CGFloat = handle == .topLeft || handle == .bottomLeft ? -1 : 1
        let verticalDirection: CGFloat = handle == .topLeft || handle == .topRight ? -1 : 1
        let availableWidth = horizontalDirection < 0 ? fixed.x : canvasSize.width - fixed.x
        let availableHeight = verticalDirection < 0 ? fixed.y : canvasSize.height - fixed.y

        let desiredWidth = abs(target.x - fixed.x)
        let desiredHeight = abs(target.y - fixed.y)
        let minimumWidth = min(minimumDimension, max(0, availableWidth))
        let minimumHeight = min(minimumDimension, max(0, availableHeight))
        var width = min(max(desiredWidth, minimumWidth), max(0, availableWidth))
        var height = min(max(desiredHeight, minimumHeight), max(0, availableHeight))

        if mark.tool == .circle {
            let maximumSide = max(0, min(availableWidth, availableHeight))
            let minimumSide = min(minimumDimension, maximumSide)
            let side = min(max(max(desiredWidth, desiredHeight), minimumSide), maximumSide)
            width = side
            height = side
        }

        let dragged = CGPoint(
            x: fixed.x + horizontalDirection * width,
            y: fixed.y + verticalDirection * height
        )
        let newBounds = CGRect(
            x: min(fixed.x, dragged.x),
            y: min(fixed.y, dragged.y),
            width: abs(dragged.x - fixed.x),
            height: abs(dragged.y - fixed.y)
        )

        var resized = mark
        switch mark.tool {
        case .rectangle:
            resized.points = [
                normalizedPoint(newBounds.origin, in: canvasSize),
                normalizedPoint(
                    CGPoint(x: newBounds.maxX, y: newBounds.maxY),
                    in: canvasSize
                )
            ]
        case .circle:
            let center = CGPoint(x: newBounds.midX, y: newBounds.midY)
            resized.points = [
                normalizedPoint(center, in: canvasSize),
                normalizedPoint(CGPoint(x: newBounds.maxX, y: center.y), in: canvasSize)
            ]
        case .freehand:
            resized.points = mark.points.map { normalized in
                let point = normalized.point(in: canvasSize)
                let horizontalFraction = originalBounds.width > 0
                    ? (point.x - originalBounds.minX) / originalBounds.width
                    : 0.5
                let verticalFraction = originalBounds.height > 0
                    ? (point.y - originalBounds.minY) / originalBounds.height
                    : 0.5
                return normalizedPoint(
                    CGPoint(
                        x: newBounds.minX + horizontalFraction * newBounds.width,
                        y: newBounds.minY + verticalFraction * newBounds.height
                    ),
                    in: canvasSize
                )
            }
        case .select:
            break
        }
        return resized
    }

    private static func oppositeCorner(of handle: MarkupResizeHandle, in bounds: CGRect) -> CGPoint {
        switch handle {
        case .topLeft:
            return CGPoint(x: bounds.maxX, y: bounds.maxY)
        case .topRight:
            return CGPoint(x: bounds.minX, y: bounds.maxY)
        case .bottomLeft:
            return CGPoint(x: bounds.maxX, y: bounds.minY)
        case .bottomRight:
            return CGPoint(x: bounds.minX, y: bounds.minY)
        }
    }

    private static func distance(
        from point: CGPoint,
        toSegmentFrom start: CGPoint,
        to end: CGPoint
    ) -> CGFloat {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else {
            return hypot(point.x - start.x, point.y - start.y)
        }
        let projection = ((point.x - start.x) * dx + (point.y - start.y) * dy) / lengthSquared
        let amount = min(max(projection, 0), 1)
        let closest = CGPoint(x: start.x + amount * dx, y: start.y + amount * dy)
        return hypot(point.x - closest.x, point.y - closest.y)
    }
}
