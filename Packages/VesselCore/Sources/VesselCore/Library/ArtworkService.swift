import Foundation

/// Cover art: user-picked images are copied into `Covers/`; SteamGridDB is optional and keyed by the user.
public struct ArtworkService: Sendable {
    public let paths: AppPaths
    public static let apiBase = URL(string: "https://www.steamgriddb.com/api/v2")

    public init(paths: AppPaths) {
        self.paths = paths
    }

    /// Copies a local image into the covers folder and returns its new path.
    public func importCover(from source: URL, for gameID: UUID) throws -> URL {
        let ext = source.pathExtension.isEmpty ? "png" : source.pathExtension.lowercased()
        guard ["png", "jpg", "jpeg", "webp", "heic", "gif", "tiff"].contains(ext) else {
            throw VesselError.fileSystem("\(source.lastPathComponent) is not an image.")
        }
        let destination = paths.coversRoot.appendingPathComponent("\(gameID.uuidString)-\(UUID().uuidString.prefix(6)).\(ext)")
        do {
            try FileManager.default.createDirectory(at: paths.coversRoot, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: source, to: destination)
        } catch {
            throw VesselError.fileSystem("Could not copy the cover image: \(error.localizedDescription)")
        }
        return destination
    }

    public func removeCovers(for gameID: UUID) {
        let prefix = gameID.uuidString
        let files = (try? FileManager.default.contentsOfDirectory(at: paths.coversRoot, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix(prefix) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Searches SteamGridDB for a 600×900 grid (portrait cover) and downloads the top result.
    public func fetchCover(for game: Game, apiKey: String) async throws -> URL {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw VesselError.missingAPIKey }
        guard let base = Self.apiBase else { throw VesselError.network("Invalid API URL") }

        let gameID: Int
        if let steam = game.steamAppID {
            struct Lookup: Decodable { struct D: Decodable { let id: Int }; let success: Bool; let data: D? }
            let lookup: Lookup = try await get(base.appendingPathComponent("games/steam/\(steam)"), key: key)
            guard let id = lookup.data?.id else { throw VesselError.artworkNotFound(game.name) }
            gameID = id
        } else {
            struct Search: Decodable { struct D: Decodable { let id: Int }; let success: Bool; let data: [D] }
            let term = game.name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? game.name
            guard let url = URL(string: base.absoluteString + "/search/autocomplete/" + term) else {
                throw VesselError.artworkNotFound(game.name)
            }
            let search: Search = try await get(url, key: key)
            guard let first = search.data.first else { throw VesselError.artworkNotFound(game.name) }
            gameID = first.id
        }

        struct Grids: Decodable { struct G: Decodable { let url: String }; let success: Bool; let data: [G] }
        var components = URLComponents(url: base.appendingPathComponent("grids/game/\(gameID)"), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "dimensions", value: "600x900"),
                                  URLQueryItem(name: "types", value: "static")]
        guard let gridsURL = components?.url else { throw VesselError.artworkNotFound(game.name) }
        let grids: Grids = try await get(gridsURL, key: key)
        guard let imageString = grids.data.first?.url, let imageURL = URL(string: imageString) else {
            throw VesselError.artworkNotFound(game.name)
        }
        let (data, response) = try await URLSession.shared.data(from: imageURL)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw VesselError.httpStatus(http.statusCode, imageURL)
        }
        let ext = imageURL.pathExtension.isEmpty ? "png" : imageURL.pathExtension
        let destination = paths.coversRoot.appendingPathComponent("\(game.id.uuidString)-sgdb.\(ext)")
        do {
            try FileManager.default.createDirectory(at: paths.coversRoot, withIntermediateDirectories: true)
            try data.write(to: destination, options: .atomic)
        } catch {
            throw VesselError.fileSystem("Could not save the cover: \(error.localizedDescription)")
        }
        return destination
    }

    private func get<T: Decodable>(_ url: URL, key: String) async throws -> T {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue(AppIdentity.userAgent, forHTTPHeaderField: "User-Agent")
        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: request)
        } catch {
            throw VesselError.network(error.localizedDescription)
        }
        let (data, response) = result
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 401 || http.statusCode == 403 { throw VesselError.missingAPIKey }
            if http.statusCode == 404 { throw VesselError.artworkNotFound(url.lastPathComponent) }
            guard http.statusCode == 200 else { throw VesselError.httpStatus(http.statusCode, url) }
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw VesselError.parseError("SteamGridDB response: \(error.localizedDescription)")
        }
    }
}
