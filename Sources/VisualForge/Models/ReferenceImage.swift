import Foundation
import ImageIO

struct ReferenceImage: Identifiable, Codable, Equatable, Sendable {
    enum Source: String, Codable, Sendable {
        case localFile
        case remoteURL
    }

    static let supportedExtensions = [
        "jpg", "jpeg", "png", "webp", "bmp", "tif", "tiff", "gif", "heic", "heif"
    ]

    let id: UUID
    let source: Source
    let value: String

    init(localURL: URL) {
        id = UUID()
        source = .localFile
        value = localURL.path
    }

    init(remoteURL: URL) {
        id = UUID()
        source = .remoteURL
        value = remoteURL.absoluteString
    }

    var displayName: String {
        switch source {
        case .localFile:
            return URL(fileURLWithPath: value).lastPathComponent
        case .remoteURL:
            return URL(string: value)?.lastPathComponent.nonEmpty ?? URL(string: value)?.host ?? "Remote image"
        }
    }

    var fileExtension: String {
        switch source {
        case .localFile:
            return URL(fileURLWithPath: value).pathExtension.lowercased()
        case .remoteURL:
            return URL(string: value)?.pathExtension.lowercased() ?? ""
        }
    }

    var isPNG: Bool { fileExtension == "png" }
    var canBeTransparentPNGReference: Bool {
        switch source {
        case .localFile:
            guard isPNG,
                  let imageSource = CGImageSourceCreateWithURL(URL(fileURLWithPath: value) as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil)
            else { return false }
            switch image.alphaInfo {
            case .premultipliedLast, .premultipliedFirst, .last, .first, .alphaOnly:
                return true
            case .none, .noneSkipLast, .noneSkipFirst:
                return false
            @unknown default:
                return false
            }
        case .remoteURL:
            return isPNG || fileExtension.isEmpty
        }
    }

    func apiValue() throws -> String {
        switch source {
        case .remoteURL:
            guard let url = URL(string: value),
                  let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme),
                  url.host != nil
            else {
                throw ForgeError.invalidReferenceImageURL
            }
            return value
        case .localFile:
            guard Self.supportedExtensions.contains(fileExtension) else {
                throw ForgeError.unsupportedReferenceImage(displayName)
            }
            do {
                let data = try Data(contentsOf: URL(fileURLWithPath: value))
                guard !data.isEmpty else { throw ForgeError.unreadableReferenceImage(displayName) }
                return "data:\(Self.mimeType(for: fileExtension));base64,\(data.base64EncodedString())"
            } catch let error as ForgeError {
                throw error
            } catch {
                throw ForgeError.unreadableReferenceImage(displayName)
            }
        }
    }

    static func validatedRemoteURL(_ input: String) throws -> URL {
        let clean = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: clean),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host != nil
        else {
            throw ForgeError.invalidReferenceImageURL
        }
        return url
    }

    private static func mimeType(for fileExtension: String) -> String {
        switch fileExtension {
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "webp": return "image/webp"
        case "bmp": return "image/bmp"
        case "tif", "tiff": return "image/tiff"
        case "gif": return "image/gif"
        case "heic": return "image/heic"
        case "heif": return "image/heif"
        default: return "application/octet-stream"
        }
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
