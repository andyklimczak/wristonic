import CryptoKit
import Foundation

enum SubsonicClientError: LocalizedError {
    case invalidResponse
    case requestFailed
    case server(String)
    case unsupportedMediaType
    case missingPayload(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return String(localized: "The server returned an invalid response.")
        case .requestFailed:
            return String(localized: "The Subsonic request failed.")
        case .server(let message):
            return message
        case .unsupportedMediaType:
            return String(localized: "The server did not provide a watch-compatible file.")
        case .missingPayload(let payload):
            return String(localized: "The server response was missing \(payload).")
        }
    }
}

struct StreamCandidate {
    var request: URLRequest
    var fileExtension: String
}

final class SubsonicClient {
    private let configuration: ServerConfiguration
    private let transport: Transporting
    private let authSalt: String

    init(configuration: ServerConfiguration, transport: Transporting) {
        self.configuration = configuration
        self.transport = transport
        self.authSalt = Self.randomSalt()
    }

    func ping(timeoutInterval: TimeInterval? = nil) async throws {
        _ = try await requestDictionary(path: "ping", timeoutInterval: timeoutInterval)
    }

    func artists() async throws -> [ArtistSummary] {
        let root = try await requestDictionary(path: "getArtists", cachePolicy: .reloadIgnoringLocalCacheData)
        guard let artistsContainer = root["artists"] as? [String: Any] else {
            throw SubsonicClientError.missingPayload("artists")
        }
        let indexes = Self.dictionaryArray(from: artistsContainer["index"])
        let artists = indexes.flatMap { Self.dictionaryArray(from: $0["artist"]) }
        return artists
            .map(Self.parseArtist)
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func albums(for artistID: String) async throws -> [AlbumSummary] {
        let root = try await requestDictionary(
            path: "getArtist",
            queryItems: [URLQueryItem(name: "id", value: artistID)],
            cachePolicy: .reloadIgnoringLocalCacheData
        )
        guard let artist = root["artist"] as? [String: Any] else {
            throw SubsonicClientError.missingPayload("artist")
        }
        return Self.dictionaryArray(from: artist["album"])
            .map { Self.parseAlbum($0, fallbackArtistID: artistID, fallbackArtistName: artist["name"] as? String ?? "") }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func album(id: String) async throws -> AlbumDetail {
        let root = try await requestDictionary(
            path: "getAlbum",
            queryItems: [URLQueryItem(name: "id", value: id)],
            cachePolicy: .reloadIgnoringLocalCacheData
        )
        guard let album = root["album"] as? [String: Any] else {
            throw SubsonicClientError.missingPayload("album")
        }

        let summary = Self.parseAlbum(
            album,
            fallbackArtistID: Self.stringValue(from: album["artistId"]) ?? "",
            fallbackArtistName: Self.stringValue(from: album["artist"]) ?? ""
        )
        let tracks = Self.dictionaryArray(from: album["song"]).map {
            Self.parseTrack($0, album: summary)
        }
        return AlbumDetail(album: summary, tracks: tracks.sorted { lhs, rhs in
            if lhs.discNumber == rhs.discNumber {
                return lhs.trackNumber < rhs.trackNumber
            }
            return lhs.discNumber < rhs.discNumber
        })
    }

    func albums(sortMode: AlbumSortMode) async throws -> [AlbumSummary] {
        let root = try await requestDictionary(
            path: "getAlbumList2",
            queryItems: [
                URLQueryItem(name: "type", value: sortMode.subsonicType),
                URLQueryItem(name: "size", value: "200"),
                URLQueryItem(name: "offset", value: "0")
            ],
            cachePolicy: .reloadIgnoringLocalCacheData
        )
        guard let albumList = root["albumList2"] as? [String: Any] else {
            throw SubsonicClientError.missingPayload("albumList2")
        }
        return Self.dictionaryArray(from: albumList["album"]).map {
            Self.parseAlbum(
                $0,
                fallbackArtistID: Self.stringValue(from: $0["artistId"]) ?? "",
                fallbackArtistName: Self.stringValue(from: $0["artist"]) ?? ""
            )
        }
    }

    func playlists() async throws -> [PlaylistSummary] {
        let root = try await requestDictionary(path: "getPlaylists", cachePolicy: .reloadIgnoringLocalCacheData)
        guard let playlistsContainer = root["playlists"] as? [String: Any] else {
            throw SubsonicClientError.missingPayload("playlists")
        }
        return Self.dictionaryArray(from: playlistsContainer["playlist"])
            .map(Self.parsePlaylistSummary)
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func playlist(id: String) async throws -> PlaylistDetail {
        let root = try await requestDictionary(
            path: "getPlaylist",
            queryItems: [URLQueryItem(name: "id", value: id)],
            cachePolicy: .reloadIgnoringLocalCacheData
        )
        guard let playlist = root["playlist"] as? [String: Any] else {
            throw SubsonicClientError.missingPayload("playlist")
        }

        let summary = Self.parsePlaylistSummary(playlist)
        let tracks = Self.dictionaryArray(from: playlist["entry"]).map {
            Self.parsePlaylistTrack($0, playlist: summary)
        }
        return PlaylistDetail(playlist: summary, tracks: tracks)
    }

    func internetRadioStations() async throws -> [InternetRadioStation] {
        let root = try await requestDictionary(path: "getInternetRadioStations", timeoutInterval: 8)
        guard let container = root["internetRadioStations"] as? [String: Any] else {
            throw SubsonicClientError.missingPayload("internetRadioStations")
        }
        return Self.dictionaryArray(from: container["internetRadioStation"])
            .compactMap(Self.parseInternetRadioStation)
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func coverArtURL(for coverArtID: String?) -> URL? {
        guard let coverArtID, !coverArtID.isEmpty else {
            return nil
        }
        return authenticatedURL(path: "getCoverArt", queryItems: [URLQueryItem(name: "id", value: coverArtID)])
    }

    func streamCandidates(for track: Track, preferTranscoding: Bool) -> [StreamCandidate] {
        var candidates: [StreamCandidate] = []
        if preferTranscoding {
            for format in ["aac", "mp3"] {
                let request = URLRequest(url: authenticatedURL(
                    path: "stream",
                    queryItems: [
                        URLQueryItem(name: "id", value: track.id),
                        URLQueryItem(name: "maxBitRate", value: String(configuration.preferredBitrateKbps)),
                        URLQueryItem(name: "format", value: format)
                    ]
                ))
                candidates.append(StreamCandidate(request: request, fileExtension: format))
            }
        }

        if let suffix = track.suffix?.lowercased(), Self.supportedSuffixes.contains(suffix) {
            let request = URLRequest(url: authenticatedURL(
                path: "stream",
                queryItems: [URLQueryItem(name: "id", value: track.id)]
            ))
            candidates.append(StreamCandidate(request: request, fileExtension: suffix))
        }
        return candidates
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await transport.data(for: request)
    }

    func download(for request: URLRequest) async throws -> (URL, URLResponse) {
        let result = try await transport.download(for: request)
        if let response = result.1 as? HTTPURLResponse,
           !(200...299).contains(response.statusCode) {
            try? FileManager.default.removeItem(at: result.0)
            throw SubsonicClientError.invalidResponse
        }
        return result
    }

    func reportNowPlaying(trackID: String, listenedAt: Date = Date()) async throws {
        try await scrobble(trackID: trackID, listenedAt: listenedAt, submission: false)
    }

    func scrobble(trackID: String, listenedAt: Date = Date(), submission: Bool = true) async throws {
        _ = try await requestDictionary(
            path: "scrobble",
            queryItems: [
                URLQueryItem(name: "id", value: trackID),
                URLQueryItem(name: "time", value: String(Int64(listenedAt.timeIntervalSince1970 * 1000))),
                URLQueryItem(name: "submission", value: submission ? "true" : "false")
            ]
        )
    }

    private func requestDictionary(
        path: String,
        queryItems: [URLQueryItem] = [],
        timeoutInterval: TimeInterval? = nil,
        cachePolicy: URLRequest.CachePolicy = .useProtocolCachePolicy
    ) async throws -> [String: Any] {
        let url = authenticatedURL(path: path, queryItems: queryItems)
        var request = URLRequest(url: url, cachePolicy: cachePolicy)
        if let timeoutInterval {
            request.timeoutInterval = timeoutInterval
        }
        let (data, _) = try await transport.data(for: request)
        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let root = json["subsonic-response"] as? [String: Any]
        else {
            throw SubsonicClientError.invalidResponse
        }

        if let status = root["status"] as? String, status != "ok" {
            if
                let error = root["error"] as? [String: Any],
                let message = error["message"] as? String
            {
                throw SubsonicClientError.server(message)
            }
            throw SubsonicClientError.requestFailed
        }
        return root
    }

    private func authenticatedURL(path: String, queryItems: [URLQueryItem] = []) -> URL {
        let token = Self.authToken(password: configuration.password, salt: authSalt)

        var components = URLComponents(url: configuration.baseURL, resolvingAgainstBaseURL: false) ?? URLComponents()
        let trimmedPath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = "\(trimmedPath)/rest/\(path).view"
        components.queryItems = [
            URLQueryItem(name: "u", value: configuration.username),
            URLQueryItem(name: "t", value: token),
            URLQueryItem(name: "s", value: authSalt),
            URLQueryItem(name: "v", value: "1.16.1"),
            URLQueryItem(name: "c", value: "wristonic"),
            URLQueryItem(name: "f", value: "json")
        ] + queryItems
        return components.url!
    }

    private static func parseArtist(_ dictionary: [String: Any]) -> ArtistSummary {
        ArtistSummary(
            id: stringValue(from: dictionary["id"]) ?? UUID().uuidString,
            name: stringValue(from: dictionary["name"]) ?? "",
            albumCount: intValue(from: dictionary["albumCount"]) ?? 0
        )
    }

    private static func parseAlbum(_ dictionary: [String: Any], fallbackArtistID: String, fallbackArtistName: String) -> AlbumSummary {
        AlbumSummary(
            id: stringValue(from: dictionary["id"]) ?? UUID().uuidString,
            name: stringValue(from: dictionary["name"]) ?? "",
            artistID: stringValue(from: dictionary["artistId"]) ?? fallbackArtistID,
            artistName: stringValue(from: dictionary["artist"]) ?? fallbackArtistName,
            coverArtID: stringValue(from: dictionary["coverArt"]),
            songCount: intValue(from: dictionary["songCount"]) ?? 0,
            duration: doubleValue(from: dictionary["duration"]),
            year: intValue(from: dictionary["year"]),
            createdAt: dateValue(from: dictionary["created"])
        )
    }

    private static func parseTrack(_ dictionary: [String: Any], album: AlbumSummary) -> Track {
        Track(
            id: stringValue(from: dictionary["id"]) ?? UUID().uuidString,
            albumID: stringValue(from: dictionary["albumId"]) ?? stringValue(from: dictionary["parent"]) ?? album.id,
            title: stringValue(from: dictionary["title"]) ?? "",
            artistID: stringValue(from: dictionary["artistId"]) ?? album.artistID,
            artistName: stringValue(from: dictionary["artist"]) ?? album.artistName,
            albumName: stringValue(from: dictionary["album"]) ?? album.name,
            duration: doubleValue(from: dictionary["duration"]),
            trackNumber: intValue(from: dictionary["track"]) ?? 0,
            discNumber: intValue(from: dictionary["discNumber"]) ?? 0,
            contentType: stringValue(from: dictionary["contentType"]),
            suffix: stringValue(from: dictionary["suffix"]),
            path: stringValue(from: dictionary["path"])
        )
    }

    private static func parsePlaylistSummary(_ dictionary: [String: Any]) -> PlaylistSummary {
        PlaylistSummary(
            id: stringValue(from: dictionary["id"]) ?? UUID().uuidString,
            name: stringValue(from: dictionary["name"]) ?? "",
            owner: stringValue(from: dictionary["owner"]),
            songCount: intValue(from: dictionary["songCount"]) ?? intValue(from: dictionary["entryCount"]) ?? 0,
            duration: doubleValue(from: dictionary["duration"]),
            coverArtID: stringValue(from: dictionary["coverArt"]),
            createdAt: dateValue(from: dictionary["created"]),
            changedAt: dateValue(from: dictionary["changed"])
        )
    }

    private static func parsePlaylistTrack(_ dictionary: [String: Any], playlist: PlaylistSummary) -> Track {
        let albumID = stringValue(from: dictionary["albumId"]) ?? stringValue(from: dictionary["parent"]) ?? playlist.id
        let album = AlbumSummary(
            id: albumID,
            name: stringValue(from: dictionary["album"]) ?? playlist.name,
            artistID: stringValue(from: dictionary["artistId"]) ?? "",
            artistName: stringValue(from: dictionary["artist"]) ?? playlist.owner ?? "",
            coverArtID: stringValue(from: dictionary["coverArt"]),
            songCount: 0,
            duration: nil,
            year: intValue(from: dictionary["year"]),
            createdAt: nil
        )
        return parseTrack(dictionary, album: album)
    }

    private static func parseInternetRadioStation(_ dictionary: [String: Any]) -> InternetRadioStation? {
        guard
            let streamURLString = stringValue(from: dictionary["streamUrl"]),
            let streamURL = URL(string: streamURLString)
        else {
            return nil
        }
        let homePageURL = stringValue(from: dictionary["homePageUrl"]).flatMap(URL.init(string:))
        return InternetRadioStation(
            id: stringValue(from: dictionary["id"]) ?? streamURL.absoluteString,
            name: stringValue(from: dictionary["name"]) ?? "",
            streamURL: streamURL,
            homePageURL: homePageURL,
            coverArtID: stringValue(from: dictionary["coverArt"])
        )
    }

    static func dictionaryArray(from rawValue: Any?) -> [[String: Any]] {
        if let value = rawValue as? [[String: Any]] {
            return value
        }
        if let value = rawValue as? [String: Any] {
            return [value]
        }
        return []
    }

    static func stringValue(from value: Any?) -> String? {
        switch value {
        case let value as String:
            return value
        case let value as NSNumber:
            return value.stringValue
        default:
            return nil
        }
    }

    static func intValue(from value: Any?) -> Int? {
        switch value {
        case let value as Int:
            return value
        case let value as NSNumber:
            return value.intValue
        case let value as String:
            return Int(value)
        default:
            return nil
        }
    }

    static func doubleValue(from value: Any?) -> Double? {
        switch value {
        case let value as Double:
            return value
        case let value as NSNumber:
            return value.doubleValue
        case let value as String:
            return Double(value)
        default:
            return nil
        }
    }

    static func dateValue(from value: Any?) -> Date? {
        guard let string = stringValue(from: value) else {
            return nil
        }
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: string)
    }

    static func randomSalt() -> String {
        String(UUID().uuidString.prefix(8))
    }

    static func authToken(password: String, salt: String) -> String {
        Insecure.MD5.hash(data: Data((password + salt).utf8))
            .map { String(format: "%02hhx", $0) }
            .joined()
    }

    static let supportedSuffixes: Set<String> = ["mp3", "m4a", "aac", "wav", "caf", "aif", "aiff"]

    static func fileExtension(for response: URLResponse, fallback: String) -> String {
        switch response.mimeType?.lowercased() {
        case "audio/aac", "audio/aacp", "audio/vnd.dlna.adts":
            return "aac"
        case "audio/mp4", "audio/m4a", "audio/x-m4a":
            return "m4a"
        case "audio/mpeg", "audio/mp3", "audio/x-mp3":
            return "mp3"
        case "audio/wav", "audio/x-wav":
            return "wav"
        case "audio/x-caf":
            return "caf"
        case "audio/aiff", "audio/x-aiff":
            return "aiff"
        default:
            return fallback
        }
    }
}
