import Foundation

struct ProviderConfiguration: Codable, Equatable, Sendable {
    var providerName: String
    var baseURL: String
    var generationPath: String
    var predictionPath: String
    var defaultModel: String
    var outputFolder: String
    var pollingInterval: Double

    static var atlasCloudDefault: ProviderConfiguration {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures")
        return ProviderConfiguration(
            providerName: "Atlas Cloud",
            baseURL: "https://api.atlascloud.ai",
            generationPath: "/api/v1/model/generateImage",
            predictionPath: "/api/v1/model/prediction/{id}",
            defaultModel: "seedream-3.0",
            outputFolder: pictures.appendingPathComponent("Visual Forge", isDirectory: true).path,
            pollingInterval: 2
        )
    }

    static func load() -> ProviderConfiguration {
        guard
            let data = UserDefaults.standard.data(forKey: "visualForge.providerConfiguration"),
            let saved = try? JSONDecoder().decode(ProviderConfiguration.self, from: data)
        else {
            return .atlasCloudDefault
        }
        return saved
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: "visualForge.providerConfiguration")
    }

    var atlasConfiguration: AtlasConfiguration {
        AtlasConfiguration(
            baseURL: baseURL,
            generationPath: generationPath,
            predictionPath: predictionPath,
            pollingInterval: pollingInterval
        )
    }
}

struct AtlasConfiguration: Sendable {
    let baseURL: String
    let generationPath: String
    let predictionPath: String
    let pollingInterval: Double
}
