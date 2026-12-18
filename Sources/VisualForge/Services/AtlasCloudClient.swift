import Foundation

actor AtlasCloudClient {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func submit(
        _ generation: GenerationRequest,
        configuration: AtlasConfiguration,
        apiKey: String
    ) async throws -> String {
        let url = try endpoint(baseURL: configuration.baseURL, path: configuration.generationPath)
        var uploaded: String?
        if generation.model == UpscaleOptions.model, let source = generation.referenceImages.first {
            uploaded = try await upload(source, configuration: configuration, apiKey: apiKey)
            try Task.checkCancellation()
        }
        let payload = try Self.payload(for: generation, uploaded: uploaded)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])

        let data = try await perform(request)
        return try Self.decodeSubmission(data: data)
    }

    private func upload(_ source: ReferenceImage, configuration: AtlasConfiguration, apiKey: String) async throws -> String {
        let file = URL(fileURLWithPath: source.value)
        let data = try Data(contentsOf: file)
        let boundary = "VisualForge-\(UUID().uuidString)"
        var request = URLRequest(url: try endpoint(baseURL: configuration.baseURL, path: "/api/v1/model/uploadMedia"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let ext = source.fileExtension
        guard ReferenceImage.supportedExtensions.contains(ext) else { throw ForgeError.unsupportedReferenceImage(source.displayName) }
        var body = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"input.\(ext)\"\r\nContent-Type: \(ReferenceImage.mimeType(for: ext))\r\n\r\n".utf8)
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        request.httpBody = body
        let response = try await perform(request)
        guard let root = try JSONSerialization.jsonObject(with: response) as? [String: Any],
              let url = (root["data"] as? [String: Any])?["url"] as? String ?? root["url"] as? String else {
            throw ForgeError.invalidResponse
        }
        return try ReferenceImage.validatedRemoteURL(url).absoluteString
    }

    static func payload(for generation: GenerationRequest, uploaded: String? = nil) throws -> [String: Any] {
        var payload: [String: Any] = [
            "model": generation.model,
            "prompt": generation.prompt
        ]
        for (key, value) in generation.parameters {
            payload[key] = value.foundationValue
        }
        if generation.model == UpscaleOptions.model, generation.referenceImageParameter == "image" {
            guard let uploaded else { throw ForgeError.referenceImageUnavailable }
            payload.removeValue(forKey: "prompt")
            payload["image"] = uploaded
            return payload
        }
        if let layer = generation.layer {
            guard layer.sourceID == generation.referenceImages.first?.id,
                  ImageModelCatalog.preset(id: generation.model)?.studio?.layerKeys().contains(layer.key) == true else {
                throw ForgeError.referenceImageUnavailable
            }
            payload[layer.key] = try layer.file.apiValue()
        }
        if !generation.referenceImages.isEmpty,
           let parameter = generation.referenceImageParameter {
            payload[parameter] = try generation.referenceImages.map { reference in
                if generation.model == StudioModel.nano.preset.capabilities.referenceImages?.editModelID,
                   reference.source == .localFile {
                    let file = URL(fileURLWithPath: reference.value)
                    guard ["png", "jpg", "jpeg", "webp", "heic", "heif"].contains(reference.fileExtension),
                          let bytes = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                          bytes <= 7 * 1024 * 1024 else {
                        throw ForgeError.invalidOption("Nano Banana requires PNG, JPEG, WebP, HEIC or HEIF up to 7 MB each.")
                    }
                }
                return try reference.apiValue()
            }
        }
        return payload
    }

    func prediction(
        id: String,
        configuration: AtlasConfiguration,
        apiKey: String
    ) async throws -> PredictionPhase {
        let predictionIDCharacters = CharacterSet.urlPathAllowed
            .subtracting(CharacterSet(charactersIn: "/"))
        let encodedID = id.addingPercentEncoding(withAllowedCharacters: predictionIDCharacters) ?? id
        let path = configuration.predictionPath.replacingOccurrences(of: "{id}", with: encodedID)
        let url = try endpoint(baseURL: configuration.baseURL, path: path)
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data = try await perform(request)
        return try Self.decodePrediction(data: data)
    }

    func download(
        output: String,
        apiKey: String,
        configuration: AtlasConfiguration,
        preferredFileExtension: String? = nil
    ) async throws -> DownloadedOutput {
        if output.lowercased().hasPrefix("data:image/") {
            return try Self.decodeDataURL(output)
        }
        guard let url = URL(string: output), let scheme = url.scheme, ["http", "https"].contains(scheme) else {
            return try Self.decodeRawBase64(output, preferredFileExtension: preferredFileExtension)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        if let providerURL = URL(string: configuration.baseURL),
           providerURL.scheme?.lowercased() == url.scheme?.lowercased(),
           providerURL.host?.lowercased() == url.host?.lowercased() {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ForgeError.invalidResponse }
        guard (200...299).contains(http.statusCode) else {
            throw ForgeError.requestFailed(status: http.statusCode, message: "Image download failed")
        }
        let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased()
        let fileExtension = Self.fileExtension(contentType: contentType, url: url)
        return DownloadedOutput(data: data, fileExtension: fileExtension)
    }

    private func perform(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ForgeError.invalidResponse }
        guard (200...299).contains(http.statusCode) else {
            throw ForgeError.requestFailed(
                status: http.statusCode,
                message: Self.errorMessage(from: data)
            )
        }
        return data
    }

    private func endpoint(baseURL: String, path: String) throws -> URL {
        let cleanBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let cleanPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard
            let url = URL(string: cleanBase + "/" + cleanPath),
            let scheme = url.scheme,
            ["http", "https"].contains(scheme),
            url.host != nil
        else {
            throw ForgeError.invalidBaseURL
        }
        return url
    }

    static func decodeSubmission(data: Data) throws -> String {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ForgeError.invalidResponse
        }
        let payload = (root["data"] as? [String: Any]) ?? root
        for key in ["id", "prediction_id", "task_id"] {
            if let value = payload[key] as? String, !value.isEmpty { return value }
            if let value = payload[key] as? NSNumber { return value.stringValue }
        }
        throw ForgeError.missingPredictionID
    }

    static func decodePrediction(data: Data) throws -> PredictionPhase {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ForgeError.invalidResponse
        }
        let payload = (root["data"] as? [String: Any]) ?? root
        let rawStatus = (payload["status"] as? String ?? "processing").lowercased()

        if ["completed", "complete", "succeeded", "success"].contains(rawStatus) {
            let outputs = outputValues(from: payload["outputs"] ?? payload["output"])
            guard !outputs.isEmpty else { throw ForgeError.missingOutputs }
            let seeds = outputs.map(\.seed)
            return .completed(
                outputs.map(\.value),
                seed: seedValue(from: payload["seed"] ?? root["seed"]),
                outputSeeds: seeds.contains(where: { $0 != nil }) ? seeds : []
            )
        }
        if ["failed", "error", "cancelled", "canceled"].contains(rawStatus) {
            let message = readableError(payload["error"])
                ?? payload["message"] as? String
                ?? root["message"] as? String
                ?? "Unknown provider error"
            return .failed(message)
        }
        return .processing(rawStatus)
    }

    private static func outputValues(from value: Any?) -> [(value: String, seed: Int?)] {
        if let string = value as? String { return [(string, nil)] }
        if let dictionary = value as? [String: Any] {
            for key in ["url", "image_url", "image", "output"] {
                if let nested = dictionary[key] {
                    let values = outputValues(from: nested)
                    if !values.isEmpty {
                        let seed = seedValue(from: dictionary["seed"])
                        return values.map { ($0.value, $0.seed ?? seed) }
                    }
                }
            }
        }
        if let array = value as? [Any] {
            return array.flatMap { outputValues(from: $0) }
        }
        return []
    }

    private static func seedValue(from value: Any?) -> Int? {
        guard let value,
              let data = try? JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed),
              let json = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        return GenerationSeed.value(from: json)
    }

    private static func errorMessage(from data: Data) -> String {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return String(data: data.prefix(500), encoding: .utf8) ?? "Unknown error"
        }
        return readableError(root["error"])
            ?? root["message"] as? String
            ?? ((root["data"] as? [String: Any])?["message"] as? String)
            ?? "Unknown error"
    }

    private static func readableError(_ value: Any?) -> String? {
        if let value = value as? String { return value }
        if let value = value as? [String: Any] {
            return value["message"] as? String ?? value["detail"] as? String
        }
        return nil
    }

    private static func decodeDataURL(_ value: String) throws -> DownloadedOutput {
        guard let comma = value.firstIndex(of: ",") else { throw ForgeError.invalidOutputURL }
        let header = String(value[..<comma]).lowercased()
        let encoded = String(value[value.index(after: comma)...])
        guard header.contains(";base64"), let data = Data(base64Encoded: encoded) else {
            throw ForgeError.invalidOutputURL
        }
        let contentType = header
            .replacingOccurrences(of: "data:", with: "")
            .replacingOccurrences(of: ";base64", with: "")
        return DownloadedOutput(data: data, fileExtension: fileExtension(contentType: contentType, url: nil))
    }

    static func decodeRawBase64(
        _ value: String,
        preferredFileExtension: String? = nil
    ) throws -> DownloadedOutput {
        let encoded = value.filter { !$0.isWhitespace }
        let base64Characters = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=")
        guard encoded.count >= 8,
              encoded.unicodeScalars.allSatisfy(base64Characters.contains),
              let data = Data(base64Encoded: encoded),
              !data.isEmpty
        else {
            throw ForgeError.invalidOutputURL
        }
        let detected = imageExtension(for: data)
        let fallback = normalizedFileExtension(preferredFileExtension) ?? "png"
        return DownloadedOutput(data: data, fileExtension: detected ?? fallback)
    }

    private static func imageExtension(for data: Data) -> String? {
        let bytes = [UInt8](data.prefix(12))
        if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return "png" }
        if bytes.count >= 12,
           String(bytes: bytes[0..<4], encoding: .ascii) == "RIFF",
           String(bytes: bytes[8..<12], encoding: .ascii) == "WEBP" {
            return "webp"
        }
        return nil
    }

    private static func normalizedFileExtension(_ value: String?) -> String? {
        switch value?.lowercased() {
        case "jpeg", "jpg": return "jpg"
        case "png": return "png"
        default: return nil
        }
    }

    private static func fileExtension(contentType: String?, url: URL?) -> String {
        switch contentType?.split(separator: ";").first.map(String.init) {
        case "image/jpeg": return "jpg"
        case "image/webp": return "webp"
        case "image/heic", "image/heif": return "heic"
        case "image/gif": return "gif"
        case "image/tiff": return "tiff"
        default:
            let candidate = url?.pathExtension.lowercased() ?? ""
            let safeExtensions: Set<String> = ["png", "jpg", "jpeg", "webp", "heic", "gif", "tiff"]
            return safeExtensions.contains(candidate) ? candidate : "png"
        }
    }
}
