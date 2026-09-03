import AppKit
import ImageIO
import SwiftUI

@MainActor
struct CachedLocalImage: View {
    let path: String
    let maximumPixelSize: Int

    @State private var image: NSImage?
    @State private var failedToLoad = false

    private var cacheKey: String {
        "\(URL(fileURLWithPath: path).standardizedFileURL.path)#\(maximumPixelSize)"
    }

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else if failedToLoad {
                Image(systemName: "photo.badge.exclamationmark")
                    .resizable()
                    .scaledToFit()
                    .padding(12)
                    .foregroundStyle(ForgePalette.muted)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .tint(ForgePalette.muted)
            }
        }
        .task(id: cacheKey) {
            await loadImage()
        }
    }

    private func loadImage() async {
        image = nil
        failedToLoad = false

        if let cached = LocalImageCache.shared.image(forKey: cacheKey) {
            image = cached
            return
        }

        let url = URL(fileURLWithPath: path).standardizedFileURL
        let maximumPixelSize = maximumPixelSize
        let decoded = await Task.detached(priority: .userInitiated) {
            LocalImageDecoder.thumbnail(at: url, maximumPixelSize: maximumPixelSize)
        }.value

        guard !Task.isCancelled else { return }
        guard let decoded else {
            failedToLoad = true
            return
        }

        let loaded = NSImage(
            cgImage: decoded.image,
            size: NSSize(width: decoded.image.width, height: decoded.image.height)
        )
        LocalImageCache.shared.insert(
            loaded,
            forKey: cacheKey,
            cost: decoded.image.bytesPerRow * decoded.image.height
        )
        image = loaded
    }
}

@MainActor
private final class LocalImageCache {
    static let shared = LocalImageCache()

    private let images: NSCache<NSString, NSImage>

    private init() {
        images = NSCache<NSString, NSImage>()
        images.countLimit = 64
        images.totalCostLimit = 256 * 1_024 * 1_024
    }

    func image(forKey key: String) -> NSImage? {
        images.object(forKey: key as NSString)
    }

    func insert(_ image: NSImage, forKey key: String, cost: Int) {
        images.setObject(image, forKey: key as NSString, cost: cost)
    }
}

private struct DecodedLocalImage: @unchecked Sendable {
    let image: CGImage
}

private enum LocalImageDecoder {
    static func thumbnail(at url: URL, maximumPixelSize: Int) -> DecodedLocalImage? {
        guard maximumPixelSize > 0,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return DecodedLocalImage(image: image)
    }
}
