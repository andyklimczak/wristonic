import XCTest
@testable import wristonic_Watch_App

@MainActor
final class LibraryRepositoryTests: XCTestCase {
    func testRecentlyAddedAlbumsForceRefreshUpdatesCachedList() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let settingsStore = makeSettingsStore(name: UUID().uuidString)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        transport.dataResponses["getAlbumList2"] = Data(DemoMode.albumListPayload.utf8)

        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: settingsStore,
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [] }
        )

        let initialAlbums = try await repository.albums(sortMode: .recentlyAdded)
        transport.dataResponses["getAlbumList2"] = Data(Self.albumListPayload(withLeadingAlbumID: "album-4", name: "Fresh Addition").utf8)

        let refreshedAlbums = try await repository.albums(sortMode: .recentlyAdded, forceRefresh: true)

        XCTAssertEqual(initialAlbums.first?.id, "album-1")
        XCTAssertEqual(refreshedAlbums.first?.id, "album-4")
        XCTAssertEqual(transport.requests.filter { $0.url?.lastPathComponent == "getAlbumList2.view" }.count, 2)
    }

    func testAlbumBackgroundRefreshUpdatesCachedList() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let settingsStore = makeSettingsStore(name: UUID().uuidString)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        transport.dataResponses["getAlbumList2"] = Data(DemoMode.albumListPayload.utf8)

        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: settingsStore,
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [] }
        )

        _ = try await repository.albums(sortMode: .recentlyAdded)
        transport.dataResponses["getAlbumList2"] = Data(Self.albumListPayload(withLeadingAlbumID: "album-4", name: "Fresh Addition").utf8)

        try await repository.refreshAlbumsInBackground(sortMode: .recentlyAdded)?.value

        XCTAssertEqual(repository.cachedSnapshot.albumsBySort[AlbumSortMode.recentlyAdded.rawValue]?.first?.id, "album-4")
        XCTAssertEqual(transport.requests.filter { $0.url?.lastPathComponent == "getAlbumList2.view" }.count, 2)
    }

    func testAlbumBackgroundRefreshKeepsCacheOnFailureAndAppliesEmptyResultForSelectedSort() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        transport.dataResponses["getAlbumList2"] = Data(DemoMode.albumListPayload.utf8)
        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: makeSettingsStore(name: UUID().uuidString),
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [] }
        )
        let sort = AlbumSortMode.recentlyAdded
        let initial = try await repository.albums(sortMode: sort)
        let alphabetical = try await repository.albums(sortMode: .alphabeticalByName)
        XCTAssertFalse(initial.isEmpty)

        transport.dataResponses["getAlbumList2"] = nil
        try await repository.refreshAlbumsInBackground(sortMode: sort)?.value
        XCTAssertEqual(repository.cachedSnapshot.albumsBySort[sort.rawValue], initial)

        transport.dataResponses["getAlbumList2"] = Data("""
        { "subsonic-response": { "status": "ok", "albumList2": { "album": [] } } }
        """.utf8)
        try await repository.refreshAlbumsInBackground(sortMode: sort)?.value

        XCTAssertEqual(repository.cachedSnapshot.albumsBySort[sort.rawValue], [])
        XCTAssertEqual(repository.cachedSnapshot.albumsBySort[AlbumSortMode.alphabeticalByName.rawValue], alphabetical)
        XCTAssertEqual(transport.requests.map(\.cachePolicy), Array(repeating: .reloadIgnoringLocalCacheData, count: 4))

        transport.dataResponses["getAlbumList2"] = nil
        let fallback = try await repository.albums(sortMode: sort, forceRefresh: true)
        XCTAssertTrue(fallback.isEmpty)
    }

    func testArtistsForceRefreshUpdatesCachedList() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let settingsStore = makeSettingsStore(name: UUID().uuidString)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        transport.dataResponses["getArtists"] = Data(DemoMode.artistsPayload.utf8)

        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: settingsStore,
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [] }
        )

        let initialArtists = try await repository.artists()
        transport.dataResponses["getArtists"] = Data(Self.artistsPayload(withLeadingArtistID: "artist-3", name: "Aardvark Addition").utf8)

        let refreshedArtists = try await repository.artists(forceRefresh: true)

        XCTAssertEqual(initialArtists.first?.id, "artist-1")
        XCTAssertEqual(refreshedArtists.first?.id, "artist-3")
        XCTAssertEqual(transport.requests.filter { $0.url?.lastPathComponent == "getArtists.view" }.count, 2)
    }

    func testArtistsBackgroundRefreshKeepsCacheOnFailureAndAppliesEmptyResult() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        transport.dataResponses["getArtists"] = Data(DemoMode.artistsPayload.utf8)
        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: makeSettingsStore(name: UUID().uuidString),
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [] }
        )

        let initial = try await repository.artists()
        XCTAssertFalse(initial.isEmpty)

        transport.dataResponses["getArtists"] = nil
        try await repository.refreshArtistsInBackground()?.value
        XCTAssertEqual(repository.cachedSnapshot.artists, initial)

        transport.dataResponses["getArtists"] = Data("""
        { "subsonic-response": { "status": "ok", "artists": { "index": [] } } }
        """.utf8)
        try await repository.refreshArtistsInBackground()?.value

        XCTAssertTrue(repository.cachedSnapshot.artists.isEmpty)
        XCTAssertEqual(transport.requests.map(\.cachePolicy), Array(repeating: .reloadIgnoringLocalCacheData, count: 3))
    }

    func testArtistAlbumsForceRefreshUpdatesCachedList() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let settingsStore = makeSettingsStore(name: UUID().uuidString)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        transport.dataResponses["getArtist"] = Data(DemoMode.artistPayloads["artist-1"]!.utf8)

        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: settingsStore,
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [] }
        )

        let initialAlbums = try await repository.artistAlbums(artistID: "artist-1")
        transport.dataResponses["getArtist"] = Data(Self.artistPayload(withLeadingAlbumID: "album-4", name: "Aardvark Album").utf8)

        let refreshedAlbums = try await repository.artistAlbums(artistID: "artist-1", forceRefresh: true)

        XCTAssertEqual(initialAlbums.first?.id, "album-1")
        XCTAssertEqual(refreshedAlbums.first?.id, "album-4")
        XCTAssertEqual(transport.requests.filter { $0.url?.lastPathComponent == "getArtist.view" }.count, 2)
    }

    func testArtistAlbumRefreshReplacesCachedAlbumsWithEmptyList() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        transport.dataResponses["getArtist"] = Data(try XCTUnwrap(DemoMode.artistPayloads["artist-1"]).utf8)
        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: makeSettingsStore(name: UUID().uuidString),
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [] }
        )

        let initial = try await repository.artistAlbums(artistID: "artist-1")
        XCTAssertFalse(initial.isEmpty)
        transport.dataResponses["getArtist"] = Data("""
        { "subsonic-response": { "status": "ok", "artist": { "id": "artist-1", "album": [] } } }
        """.utf8)

        try await repository.refreshArtistAlbumsInBackground(artistID: "artist-1")?.value

        XCTAssertEqual(repository.cachedSnapshot.albumsByArtist["artist-1"], [])
        XCTAssertEqual(transport.requests.last?.cachePolicy, .reloadIgnoringLocalCacheData)

        transport.dataResponses["getArtist"] = nil
        try await repository.refreshArtistAlbumsInBackground(artistID: "artist-1")?.value
        XCTAssertEqual(repository.cachedSnapshot.albumsByArtist["artist-1"], [])
    }

    func testOfflineOnlyFiltersArtistsAndAlbumsFromDownloads() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let settingsStore = makeSettingsStore(name: UUID().uuidString, offlineOnly: true)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let record = DownloadRecord(
            album: AlbumSummary(id: "album-1", name: "Analog Dawn", artistID: "artist-1", artistName: "Aurora Echo", coverArtID: nil, songCount: 2, duration: 420, year: 2024, createdAt: nil),
            tracks: [
                Track(id: "track-1", albumID: "album-1", title: "First Light", artistID: "artist-1", artistName: "Aurora Echo", albumName: "Analog Dawn", duration: 210, trackNumber: 1, discNumber: 1, contentType: "audio/mpeg", suffix: "mp3", path: nil)
            ],
            downloadedTracks: [
                DownloadedTrackRecord(trackID: "track-1", relativePath: "album-1/1-track-1.mp3", bytes: 1024)
            ],
            pinned: false,
            state: DownloadState(status: .downloaded, progress: 1, errorMessage: nil),
            downloadedAt: Date(),
            totalBytes: 1024,
            playCount: 1,
            lastPlayedAt: Date()
        )

        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: settingsStore,
            clientProvider: { try makeClient() },
            downloadRecordsProvider: { [record] }
        )

        let artists = try await repository.artists()
        let albums = try await repository.albums(sortMode: .alphabeticalByName)
        let detail = try await repository.albumDetail(albumID: "album-1")

        XCTAssertEqual(artists.map(\.name), ["Aurora Echo"])
        XCTAssertEqual(albums.map(\.name), ["Analog Dawn"])
        XCTAssertEqual(detail.tracks.first?.title, "First Light")
    }

    func testOnlineAlbumDetailFetchesAddedTrackEvenWhenCached() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        transport.dataResponses["getAlbum"] = Data("""
        {
          "subsonic-response": {
            "status": "ok",
            "album": {
              "id": "album-1", "name": "Analog Dawn", "songCount": 1,
              "song": [{ "id": "track-1", "title": "First Light", "track": 1 }]
            }
          }
        }
        """.utf8)
        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: makeSettingsStore(name: UUID().uuidString),
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [] }
        )

        _ = try await repository.albumDetail(albumID: "album-1")
        transport.dataResponses["getAlbum"] = Data(try XCTUnwrap(DemoMode.albumPayloads["album-1"]).utf8)

        XCTAssertEqual(repository.storedAlbumDetail(for: "album-1")?.tracks.map(\.id), ["track-1"])
        let refreshed = try await repository.albumDetail(albumID: "album-1")

        XCTAssertEqual(refreshed.tracks.map(\.id), ["track-1", "track-2"])
        XCTAssertEqual(repository.storedAlbumDetail(for: "album-1"), refreshed)
        XCTAssertEqual(transport.requests.map { $0.url?.lastPathComponent }, ["getAlbum.view", "getAlbum.view"])
        XCTAssertEqual(transport.requests.last?.cachePolicy, .reloadIgnoringLocalCacheData)

        transport.dataResponses["getAlbum"] = nil
        let fallback = try await repository.albumDetail(albumID: "album-1")

        XCTAssertEqual(fallback, refreshed)
        XCTAssertEqual(repository.storedAlbumDetail(for: "album-1"), refreshed)
    }

    func testOfflineOnlyAlbumDetailDoesNotFetchUncachedAlbum() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        transport.dataResponses["getAlbum"] = Data(try XCTUnwrap(DemoMode.albumPayloads["album-1"]).utf8)
        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: makeSettingsStore(name: UUID().uuidString, offlineOnly: true),
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [] }
        )

        do {
            _ = try await repository.albumDetail(albumID: "album-1")
            XCTFail("Expected no album detail without cached data or a download")
        } catch SubsonicClientError.missingPayload("album") {
            XCTAssertTrue(transport.requests.isEmpty)
        }
    }

    func testDownloadedAlbumDetailFallsBackToLocalTracksWhenServerFetchFails() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let settingsStore = makeSettingsStore(name: UUID().uuidString, offlineOnly: false)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        let record = DownloadRecord(
            album: AlbumSummary(id: "album-1", name: "Analog Dawn", artistID: "artist-1", artistName: "Aurora Echo", coverArtID: nil, songCount: 2, duration: 420, year: 2024, createdAt: nil),
            tracks: [
                Track(id: "track-1", albumID: "album-1", title: "First Light", artistID: "artist-1", artistName: "Aurora Echo", albumName: "Analog Dawn", duration: 210, trackNumber: 1, discNumber: 1, contentType: "audio/mpeg", suffix: "mp3", path: nil)
            ],
            downloadedTracks: [
                DownloadedTrackRecord(trackID: "track-1", relativePath: "album-1/1-track-1.mp3", bytes: 1024)
            ],
            pinned: false,
            state: DownloadState(status: .downloaded, progress: 1, errorMessage: nil),
            downloadedAt: Date(),
            totalBytes: 1024,
            playCount: 1,
            lastPlayedAt: Date()
        )

        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: settingsStore,
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [record] }
        )

        let detail = try await repository.albumDetail(albumID: "album-1")

        XCTAssertEqual(transport.requests.map { $0.url?.lastPathComponent }, ["getAlbum.view"])
        XCTAssertEqual(detail.album.name, "Analog Dawn")
        XCTAssertEqual(detail.tracks.map(\.title), ["First Light"])
    }

    func testPlaylistsCacheAfterFetch() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let settingsStore = makeSettingsStore(name: UUID().uuidString)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))

        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: settingsStore,
            clientProvider: { try makeClient() },
            downloadRecordsProvider: { [] }
        )

        let playlists = try await repository.playlists()
        let detail = try await repository.playlistDetail(playlistID: "playlist-1")

        XCTAssertEqual(playlists.map(\.name), ["Run", "Short Mix"])
        XCTAssertEqual(repository.cachedSnapshot.playlists.count, 2)
        XCTAssertEqual(detail.tracks.map(\.id), ["track-1", "track-2", "track-3", "track-4"])
        XCTAssertEqual(repository.cachedSnapshot.playlistDetails["playlist-1"]?.playlist.name, "Run")
    }

    func testOnlinePlaylistListRefreshesEvenWhenCached() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        transport.dataResponses["getPlaylists"] = Data(DemoMode.playlistsPayload.utf8)
        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: makeSettingsStore(name: UUID().uuidString),
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [] }
        )

        let initial = try await repository.playlists()
        XCTAssertEqual(initial.map(\.id), ["playlist-1", "playlist-2"])
        transport.dataResponses["getPlaylists"] = Data("""
        { "subsonic-response": { "status": "ok", "playlists": {
          "playlist": [{ "id": "playlist-3", "name": "Fresh Mix" }]
        } } }
        """.utf8)
        let refreshed = try await repository.playlists()

        XCTAssertEqual(refreshed.map(\.id), ["playlist-3"])
        XCTAssertEqual(repository.cachedSnapshot.playlists, refreshed)
        XCTAssertEqual(transport.requests.map { $0.url?.lastPathComponent }, ["getPlaylists.view", "getPlaylists.view"])
        XCTAssertEqual(transport.requests.last?.cachePolicy, .reloadIgnoringLocalCacheData)

        transport.dataResponses["getPlaylists"] = Data("""
        { "subsonic-response": { "status": "ok", "playlists": {} } }
        """.utf8)
        let empty = try await repository.playlists()
        XCTAssertTrue(empty.isEmpty)
        XCTAssertTrue(repository.cachedSnapshot.playlists.isEmpty)
    }

    func testOnlinePlaylistDetailFetchesTrackChangesEvenWhenCached() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let transport = RecordingTransport()
        transport.dataResponses["getPlaylist"] = Data("""
        {
          "subsonic-response": {
            "status": "ok",
            "playlist": {
              "id": "playlist-1", "name": "Run", "songCount": 3,
              "entry": [{ "id": "track-2" }, { "id": "track-1" }, { "id": "track-removed" }]
            }
          }
        }
        """.utf8)
        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: makeSettingsStore(name: UUID().uuidString),
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [] }
        )

        _ = try await repository.playlistDetail(playlistID: "playlist-1")
        transport.dataResponses["getPlaylist"] = Data(try XCTUnwrap(DemoMode.playlistPayloads["playlist-1"]).utf8)

        XCTAssertEqual(repository.storedPlaylistDetail(for: "playlist-1")?.tracks.map(\.id), ["track-2", "track-1", "track-removed"])
        let refreshed = try await repository.playlistDetail(playlistID: "playlist-1")

        XCTAssertEqual(refreshed.tracks.map(\.id), ["track-1", "track-2", "track-3", "track-4"])
        XCTAssertEqual(repository.storedPlaylistDetail(for: "playlist-1"), refreshed)
        XCTAssertEqual(transport.requests.map { $0.url?.lastPathComponent }, ["getPlaylist.view", "getPlaylist.view"])
        XCTAssertEqual(transport.requests.last?.cachePolicy, .reloadIgnoringLocalCacheData)

        transport.dataResponses["getPlaylist"] = nil
        let fallback = try await repository.playlistDetail(playlistID: "playlist-1")
        XCTAssertEqual(fallback, refreshed)
    }

    func testOfflineOnlyPlaylistDetailFiltersToDownloadedTracks() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let settingsStore = makeSettingsStore(name: UUID().uuidString, offlineOnly: true)
        let cacheStore = JSONFileStore<CachedLibrarySnapshot>(url: root.appendingPathComponent("cache.json"))
        let playlistDetail = try await makeClient().playlist(id: "playlist-1")
        try await cacheStore.save(
            CachedLibrarySnapshot(
                artists: [],
                albumsBySort: [:],
                albumsByArtist: [:],
                albumDetails: [:],
                playlists: [playlistDetail.playlist],
                playlistDetails: [playlistDetail.playlist.id: playlistDetail],
                internetRadioStations: [],
                lastUpdatedAt: Date()
            )
        )

        let record = DownloadRecord(
            album: AlbumSummary(id: "album-1", name: "Analog Dawn", artistID: "artist-1", artistName: "Aurora Echo", coverArtID: nil, songCount: 2, duration: 420, year: 2024, createdAt: nil),
            tracks: [
                Track(id: "track-1", albumID: "album-1", title: "First Light", artistID: "artist-1", artistName: "Aurora Echo", albumName: "Analog Dawn", duration: 210, trackNumber: 1, discNumber: 1, contentType: "audio/mpeg", suffix: "mp3", path: nil)
            ],
            downloadedTracks: [
                DownloadedTrackRecord(trackID: "track-1", relativePath: "album-1/1-track-1.mp3", bytes: 1024)
            ],
            pinned: false,
            state: DownloadState(status: .downloaded, progress: 1, errorMessage: nil),
            downloadedAt: Date(),
            totalBytes: 1024,
            playCount: 1,
            lastPlayedAt: Date()
        )

        let transport = RecordingTransport()
        let repository = LibraryRepository(
            cacheStore: cacheStore,
            settingsStore: settingsStore,
            clientProvider: { try makeClient(using: transport) },
            downloadRecordsProvider: { [record] }
        )
        await repository.loadCachedSnapshot()

        let playlists = try await repository.playlists()
        let offlineDetail = try await repository.playlistDetail(playlistID: "playlist-1")

        XCTAssertEqual(playlists.map(\.name), ["Run"])
        XCTAssertEqual(offlineDetail.tracks.map(\.id), ["track-1"])
        XCTAssertEqual(repository.storedPlaylistDetail(for: "playlist-1"), offlineDetail)
        XCTAssertTrue(transport.requests.isEmpty)
    }

    private static func albumListPayload(withLeadingAlbumID albumID: String, name: String) -> String {
        """
        {
          "subsonic-response": {
            "status": "ok",
            "version": "1.16.1",
            "albumList2": {
              "album": [
                { "id": "\(albumID)", "name": "\(name)", "artistId": "artist-3", "artist": "Late Arrival", "coverArt": "cover-4", "songCount": 1, "duration": 200, "year": 2026, "created": "2026-04-01T00:00:00Z" },
                { "id": "album-1", "name": "Analog Dawn", "artistId": "artist-1", "artist": "Aurora Echo", "coverArt": "cover-1", "songCount": 2, "duration": 420, "year": 2024, "created": "2026-01-01T00:00:00Z" },
                { "id": "album-2", "name": "Blue Circuit", "artistId": "artist-1", "artist": "Aurora Echo", "coverArt": "cover-2", "songCount": 2, "duration": 410, "year": 2025, "created": "2026-02-01T00:00:00Z" },
                { "id": "album-3", "name": "Night Relay", "artistId": "artist-2", "artist": "North Static", "coverArt": "cover-3", "songCount": 2, "duration": 398, "year": 2023, "created": "2026-03-01T00:00:00Z" }
              ]
            }
          }
        }
        """
    }

    private static func artistsPayload(withLeadingArtistID artistID: String, name: String) -> String {
        """
        {
          "subsonic-response": {
            "status": "ok",
            "version": "1.16.1",
            "artists": {
              "index": [
                {
                  "name": "A",
                  "artist": [
                    { "id": "\(artistID)", "name": "\(name)", "albumCount": 1 },
                    { "id": "artist-1", "name": "Aurora Echo", "albumCount": 2 }
                  ]
                },
                {
                  "name": "N",
                  "artist": [
                    { "id": "artist-2", "name": "North Static", "albumCount": 1 }
                  ]
                }
              ]
            }
          }
        }
        """
    }

    private static func artistPayload(withLeadingAlbumID albumID: String, name: String) -> String {
        """
        {
          "subsonic-response": {
            "status": "ok",
            "version": "1.16.1",
            "artist": {
              "id": "artist-1",
              "name": "Aurora Echo",
              "album": [
                { "id": "\(albumID)", "name": "\(name)", "artistId": "artist-1", "artist": "Aurora Echo", "coverArt": "cover-4", "songCount": 1, "duration": 200, "year": 2026, "created": "2026-04-01T00:00:00Z" },
                { "id": "album-1", "name": "Analog Dawn", "artistId": "artist-1", "artist": "Aurora Echo", "coverArt": "cover-1", "songCount": 2, "duration": 420, "year": 2024, "created": "2026-01-01T00:00:00Z" },
                { "id": "album-2", "name": "Blue Circuit", "artistId": "artist-1", "artist": "Aurora Echo", "coverArt": "cover-2", "songCount": 2, "duration": 410, "year": 2025, "created": "2026-02-01T00:00:00Z" }
              ]
            }
          }
        }
        """
    }
}
