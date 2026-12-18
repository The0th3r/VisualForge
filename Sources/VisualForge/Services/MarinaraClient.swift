import Foundation
import ImageIO

struct MarinaraAsset: Sendable {
    let label: String
    let png: Data
    var dataURL: String { "data:image/png;base64," + png.base64EncodedString() }

    static func prepare(_ record: GenerationRecord) throws -> [Self] {
        guard let path = record.primaryPath,
              let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let stage = record.characterStep, stage.marinara else {
            throw ForgeError.invalidOption("Cannot open this character image.")
        }
        let sheet = record.spriteSheet
        if stage == .sprites && (sheet == nil || CGImageSourceGetType(source) as String? != "public.png") {
            throw ForgeError.invalidOption("Sprites require a transparent PNG and a saved grid.")
        }
        let labels = try sheet?.validatedNames() ?? [stage.rawValue]
        let cols = sheet?.columns ?? 1, rows = sheet?.rows ?? 1
        return try labels.enumerated().map { index, label in
            let x = index % cols, y = index / cols
            let left = x * image.width / cols, top = y * image.height / rows
            let bounds = CGRect(x: left, y: top, width: (x+1)*image.width/cols-left, height: (y+1)*image.height/rows-top)
            guard let cell = image.cropping(to: bounds) else { throw ForgeError.invalidOption("Cannot crop \(label).") }
            if sheet != nil && !hasCutout(cell) {
                throw ForgeError.invalidOption("The \(label) cell is empty or lacks transparency. Regenerate the sheet with a transparent background.")
            }
            let bytes = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil) else {
                throw ForgeError.invalidOption("Cannot create PNG.")
            }
            CGImageDestinationAddImage(destination, cell, nil)
            guard CGImageDestinationFinalize(destination) else { throw ForgeError.invalidOption("Cannot encode \(label).") }
            return Self(label: label, png: bytes as Data)
        }
    }

    private static func hasCutout(_ image: CGImage) -> Bool {
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
            let pixels = context.data else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let rgba = pixels.assumingMemoryBound(to: UInt8.self)
        var clear = false, visible = false
        for i in stride(from: 3, to: image.width * image.height * 4, by: 4) {
            if rgba[i] < 16 { clear = true }
            if rgba[i] > 128 { visible = true }
            if clear && visible { return true }
        }
        return false
    }
}

private final class LocalOnly: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct MarinaraClient: Sendable {
    let id: String
    let port: UInt16
    let persona: Bool
    private static let session = URLSession(configuration: .ephemeral, delegate: LocalOnly(), delegateQueue: nil)
    var character: String { (persona ? "characters/personas/" : "characters/") + id }

    func request(_ route: String, method: String = "GET", json: [String: Any]? = nil, file: Data? = nil) throws -> URLRequest {
        guard !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-_".contains($0)) }),
              port > 0, let url = URL(string: "http://127.0.0.1:\(port)/api/\(route)") else {
            throw ForgeError.invalidOption("Enter a valid Marinara ID and port.")
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45)
        req.httpMethod = method
        req.setValue("1", forHTTPHeaderField: "x-marinara-csrf")
        if let json {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: json)
        } else if let file {
            let boundary = UUID().uuidString
            req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            var body = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"reference.png\"\r\nContent-Type: image/png\r\n\r\n".utf8)
            body.append(file)
            body.append(Data("\r\n--\(boundary)--\r\n".utf8))
            req.httpBody = body
        }
        return req
    }

    @discardableResult
    private func send(_ req: URLRequest) async throws -> [String: Any] {
        let (data, response) = try await Self.session.data(for: req)
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status), let object else {
            throw ForgeError.invalidOption(object?["error"] as? String ?? "Marinara returned an unexpected response (\(status)). Check the port and access settings.")
        }
        return object
    }

    func verify() async throws -> String {
        let result = try await send(request(character))
        guard result["id"] as? String == id else { throw ForgeError.invalidOption("Marinara ID did not match.") }
        var card = result["data"] as? [String: Any]
        if let raw = result["data"] as? String {
            card = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any]
        }
        return card?["name"] as? String ?? result["name"] as? String ?? id
    }

    func export(_ assets: [MarinaraAsset], stage: CharacterStep, replace: Bool) async throws {
        guard let first = assets.first else { throw ForgeError.invalidOption("No images to export.") }
        switch stage {
        case .avatar:
            try await send(request(character + "/avatar", method: "POST", json: ["avatar": first.dataURL]))
        case .reference:
            let uploaded = try await send(request(character + "/gallery/upload", method: "POST", file: first.png))
            guard let imageID = uploaded["id"] as? String else { throw ForgeError.invalidOption("Missing gallery image ID.") }
            do {
                let fields: [String: Any] = [
                    "characterSheetImageId": imageID, "useCharacterSheetAsReference": true
                ]
                try await send(request(character, method: "PATCH", json: persona ? fields : ["data": ["extensions": fields]]))
            } catch {
                throw ForgeError.invalidOption("Uploaded to the gallery but could not set the reference. \(error.localizedDescription)")
            }
        case .sprites:
            for (index, asset) in assets.enumerated() {
                do {
                    try await send(request("sprites/" + id, method: "POST", json: [
                        "expression": asset.label, "image": asset.dataURL, "folderId": NSNull(), "replaceExisting": replace
                    ]))
                } catch {
                    throw ForgeError.invalidOption("Saved \(index) of \(assets.count). Stopped at \(asset.label). \(error.localizedDescription)")
                }
            }
        default: throw ForgeError.invalidOption("Unsupported character step.")
        }
    }
}
