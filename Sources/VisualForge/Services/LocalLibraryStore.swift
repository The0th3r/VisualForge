import Foundation

actor LocalLibraryStore {
    private let indexURL: URL
    private var newestRevision = 0

    init(baseDirectory: URL? = nil) {
        let directory: URL
        if let baseDirectory {
            directory = baseDirectory
        } else {
            let applicationSupport = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first ?? FileManager.default.temporaryDirectory
            directory = applicationSupport.appendingPathComponent("Visual Forge", isDirectory: true)
        }
        indexURL = directory.appendingPathComponent("library.json")
    }

    func load() -> [GenerationRecord] {
        guard let data = try? Data(contentsOf: indexURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([GenerationRecord].self, from: data)) ?? []
    }

    func save(_ records: [GenerationRecord], revision: Int) throws {
        guard revision >= newestRevision else { return }
        try FileManager.default.createDirectory(
            at: indexURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(records)
        try data.write(to: indexURL, options: .atomic)
        newestRevision = revision
    }

    func saveOutput(
        _ output: DownloadedOutput,
        record: GenerationRecord,
        index: Int,
        folderPath: String
    ) throws -> String {
        var folder = URL(fileURLWithPath: folderPath, isDirectory: true)
        if let name = record.characterFolder, record.characterID != nil {
            for component in ["Characters", name] {
                guard !component.isEmpty, component != ".", component != "..", !component.contains("/") else {
                    throw ForgeError.invalidOption("Invalid character folder name.")
                }
                folder.appendPathComponent(component, isDirectory: true)
                if (try? FileManager.default.destinationOfSymbolicLink(atPath: folder.path)) != nil {
                    throw ForgeError.invalidOption("Choose an output folder without symbolic links in the character path.")
                }
            }
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let timestampFormatter = DateFormatter()
        timestampFormatter.locale = Locale(identifier: "en_US_POSIX")
        timestampFormatter.dateFormat = "yyyyMMdd-HHmmss"
        let timestamp = timestampFormatter.string(from: record.createdAt)
        let slug = Self.filenameSlug(record.prompt)
        let suffix = index == 0 ? "" : "-\(index + 1)"
        let identifier = record.characterFolder == nil ? "" : "-\(record.id.uuidString.prefix(8))"
        let filename = "\(timestamp)-\(slug)\(identifier)\(suffix).\(output.fileExtension)"
        let fileURL = folder.appendingPathComponent(filename)
        try output.data.write(to: fileURL, options: [.atomic])
        return fileURL.path
    }

    func saveMetadata(for record: GenerationRecord) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(record)
        for path in record.localPaths {
            let imageURL = URL(fileURLWithPath: path)
            let metadataURL = imageURL.deletingPathExtension().appendingPathExtension("json")
            try data.write(to: metadataURL, options: .atomic)
        }
    }

    func saveMarkedReference(
        pngData: Data,
        sourceName: String,
        outputFolderPath: String
    ) throws -> URL {
        let folder = URL(fileURLWithPath: outputFolderPath, isDirectory: true)
            .appendingPathComponent("Marked References", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let sourceStem = URL(fileURLWithPath: sourceName).deletingPathExtension().lastPathComponent
        let slug = Self.filenameSlug(sourceStem)
        let identifier = UUID().uuidString.lowercased().prefix(8)
        let fileURL = folder.appendingPathComponent("\(slug)-marked-\(identifier).png")
        try pngData.write(to: fileURL, options: .atomic)
        return fileURL
    }

    func moveFilesToTrash(for record: GenerationRecord) throws -> Int {
        let fileManager = FileManager.default
        var movedFileCount = 0

        for url in Self.deletionCandidateURLs(for: record) where fileManager.fileExists(atPath: url.path) {
            try fileManager.trashItem(at: url, resultingItemURL: nil)
            movedFileCount += 1
        }

        return movedFileCount
    }

    static func deletionCandidateURLs(for record: GenerationRecord) -> [URL] {
        var seenPaths = Set<String>()
        var candidates: [URL] = []

        for path in record.localPaths {
            let imageURL = URL(fileURLWithPath: path).standardizedFileURL
            let metadataURL = imageURL.deletingPathExtension().appendingPathExtension("json")

            for url in [metadataURL, imageURL] where seenPaths.insert(url.path).inserted {
                candidates.append(url)
            }
        }

        return candidates
    }

    static func filenameSlug(_ prompt: String) -> String {
        let lowercased = prompt.lowercased()
        let allowed = CharacterSet.alphanumerics
        let pieces = lowercased.unicodeScalars.map { allowed.contains($0) ? Character(String($0)) : "-" }
        let raw = String(pieces)
        let compact = raw.replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let fallback = compact.isEmpty ? "generation" : compact
        return String(fallback.prefix(48)).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }
}
