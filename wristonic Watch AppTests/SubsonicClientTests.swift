import XCTest
@testable import wristonic_Watch_App

@MainActor
final class SubsonicClientTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        try skipOnGitHubActions("Skipped on GitHub Actions because these watch-hosted client tests can crash the CI simulator process.")
    }

    func testAuthTokenGenerationIsStable() {
        XCTAssertEqual(
            SubsonicClient.authToken(password: "secret", salt: "abcd1234"),
            "56f2ffee872afa6f1cec74ba0fe8baa1"
        )
    }

    func testArtistsDecodesIndexesPayload() async throws {
        let transport = RecordingTransport()
        transport.dataResponses["getArtists"] = Data(DemoMode.artistsPayload.utf8)

        let artists = try await makeClient(using: transport).artists()

        XCTAssertEqual(artists.map(\.name), ["Aurora Echo", "North Static"])
    }

    func testMissingMetadataIsNotPersistedAsLocalizedText() async throws {
        let transport = RecordingTransport()
        transport.dataResponses["getArtists"] = Data(#"{"subsonic-response":{"status":"ok","artists":{"index":[{"artist":[{"id":"missing"}]}]}}}"#.utf8)
        transport.dataResponses["getPlaylists"] = Data(#"{"subsonic-response":{"status":"ok","playlists":{"playlist":[{"id":"missing"}]}}}"#.utf8)
        transport.dataResponses["getAlbum"] = Data(#"{"subsonic-response":{"status":"ok","album":{"id":"missing","song":[{"id":"track"}]}}}"#.utf8)
        let client = try makeClient(using: transport)
        let artists = try await client.artists()
        let playlists = try await client.playlists()
        let album = try await client.album(id: "missing")
        XCTAssertEqual(artists.first?.name, "")
        XCTAssertEqual(playlists.first?.name, "")
        XCTAssertEqual(album.album.name, "")
        XCTAssertEqual(album.tracks.first?.title, "")
        XCTAssertEqual(artists.first?.displayName, String(localized: "Unknown Artist"))
        XCTAssertEqual(playlists.first?.displayName, String(localized: "Untitled Playlist"))
        XCTAssertEqual(album.tracks.first?.displayTitle, String(localized: "Unknown Track"))
    }

    func testFailedRequestWithoutServerMessageHasLocalizableIdentity() async throws {
        let transport = RecordingTransport()
        transport.dataResponses["getArtists"] = Data(#"{"subsonic-response":{"status":"failed"}}"#.utf8)
        do {
            _ = try await makeClient(using: transport).artists()
            XCTFail("Expected a failed request")
        } catch SubsonicClientError.requestFailed {
            let state = DownloadState.failure(SubsonicClientError.requestFailed)
            XCTAssertEqual(state.errorCode, "requestFailed")
            XCTAssertNil(state.errorMessage)
            XCTAssertEqual(state.localizedErrorMessage, String(localized: "The Subsonic request failed."))
        }
    }

    func testAlbumListRequestUsesExpectedSortMode() async throws {
        let transport = RecordingTransport()
        transport.dataResponses["getAlbumList2"] = Data(DemoMode.albumListPayload.utf8)

        _ = try await makeClient(using: transport).albums(sortMode: .recentlyAdded)

        let components = URLComponents(url: try XCTUnwrap(transport.requests.last?.url), resolvingAgainstBaseURL: false)
        let queryItems = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(queryItems["type"], "newest")
        XCTAssertEqual(queryItems["f"], "json")
    }

    func testAlbumListRequestSupportsRecentlyPlayedSortMode() async throws {
        let transport = RecordingTransport()
        transport.dataResponses["getAlbumList2"] = Data(DemoMode.albumListPayload.utf8)

        _ = try await makeClient(using: transport).albums(sortMode: .recentlyPlayed)

        let components = URLComponents(url: try XCTUnwrap(transport.requests.last?.url), resolvingAgainstBaseURL: false)
        let queryItems = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(queryItems["type"], "recent")
    }

    func testAlbumListRequestSupportsMostPlayedSortMode() async throws {
        let transport = RecordingTransport()
        transport.dataResponses["getAlbumList2"] = Data(DemoMode.albumListPayload.utf8)

        _ = try await makeClient(using: transport).albums(sortMode: .mostPlayed)

        let components = URLComponents(url: try XCTUnwrap(transport.requests.last?.url), resolvingAgainstBaseURL: false)
        let queryItems = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(queryItems["type"], "frequent")
    }

    func testCoverArtURLIsStableForSameClient() throws {
        let client = try makeClient()

        let firstURL = try XCTUnwrap(client.coverArtURL(for: "cover-1"))
        let secondURL = try XCTUnwrap(client.coverArtURL(for: "cover-1"))

        XCTAssertEqual(firstURL, secondURL)
    }

    func testStreamCandidatesPreferAACThenMP3ThenOriginal() throws {
        let client = try makeClient()
        let track = Track(
            id: "track-1",
            albumID: "album-1",
            title: "First Light",
            artistID: "artist-1",
            artistName: "Aurora Echo",
            albumName: "Analog Dawn",
            duration: 210,
            trackNumber: 1,
            discNumber: 1,
            contentType: "audio/mpeg",
            suffix: "mp3",
            path: nil
        )

        let candidates = client.streamCandidates(for: track, preferTranscoding: true)

        XCTAssertEqual(candidates.count, 3)
        XCTAssertTrue(candidates[0].request.url?.absoluteString.contains("format=aac") == true)
        XCTAssertTrue(candidates[1].request.url?.absoluteString.contains("format=mp3") == true)
        XCTAssertFalse(candidates[2].request.url?.absoluteString.contains("format=") == true)
    }

    func testStreamResponseUsesActualContainerExtension() {
        let url = URL(string: "https://demo.navidrome.local/rest/stream.view")!

        XCTAssertEqual(
            SubsonicClient.fileExtension(
                for: URLResponse(url: url, mimeType: "audio/aac", expectedContentLength: 0, textEncodingName: nil),
                fallback: "aac"
            ),
            "aac"
        )
        XCTAssertEqual(
            SubsonicClient.fileExtension(
                for: URLResponse(url: url, mimeType: "audio/mp4", expectedContentLength: 0, textEncodingName: nil),
                fallback: "aac"
            ),
            "m4a"
        )
    }

    func testServerErrorsBubbleMessage() async {
        let transport = RecordingTransport()
        transport.dataResponses["ping"] = Data(#"{"subsonic-response":{"status":"failed","error":{"message":"Bad credentials"}}}"#.utf8)

        do {
            try await makeClient(using: transport).ping()
            XCTFail("Expected ping to fail")
        } catch {
            XCTAssertEqual(error.localizedDescription, "Bad credentials")
        }
    }

    func testScrobbleRequestUsesSubmissionTrueAndTimestamp() async throws {
        let transport = RecordingTransport()
        transport.dataResponses["scrobble"] = Data(#"{"subsonic-response":{"status":"ok","version":"1.16.1"}}"#.utf8)
        let listenedAt = Date(timeIntervalSince1970: 1_700_000_000)

        try await makeClient(using: transport).scrobble(trackID: "track-1", listenedAt: listenedAt, submission: true)

        let components = URLComponents(url: try XCTUnwrap(transport.requests.last?.url), resolvingAgainstBaseURL: false)
        let queryItems = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(queryItems["id"], "track-1")
        XCTAssertEqual(queryItems["submission"], "true")
        XCTAssertEqual(queryItems["time"], "1700000000000")
    }

    func testNowPlayingRequestUsesSubmissionFalse() async throws {
        let transport = RecordingTransport()
        transport.dataResponses["scrobble"] = Data(#"{"subsonic-response":{"status":"ok","version":"1.16.1"}}"#.utf8)

        try await makeClient(using: transport).reportNowPlaying(trackID: "track-1")

        let components = URLComponents(url: try XCTUnwrap(transport.requests.last?.url), resolvingAgainstBaseURL: false)
        let queryItems = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(queryItems["submission"], "false")
    }

    func testInternetRadioStationsDecodePayload() async throws {
        let transport = RecordingTransport()
        transport.dataResponses["getInternetRadioStations"] = Data(DemoMode.internetRadioStationsPayload.utf8)

        let stations = try await makeClient(using: transport).internetRadioStations()

        XCTAssertEqual(stations.count, 1)
        XCTAssertEqual(stations.first?.id, "radio-1")
        XCTAssertEqual(stations.first?.name, "Demo Radio")
        XCTAssertEqual(stations.first?.streamURL.absoluteString, "https://demo.navidrome.local/radio/demo.mp3")
        XCTAssertEqual(stations.first?.homePageURL?.host(), "demo.navidrome.local")
        XCTAssertEqual(stations.first?.coverArtID, "cover-1")
    }

    func testPlaylistsRequestAndDecodePayload() async throws {
        let transport = RecordingTransport()
        transport.dataResponses["getPlaylists"] = Data(DemoMode.playlistsPayload.utf8)

        let playlists = try await makeClient(using: transport).playlists()

        XCTAssertEqual(playlists.map(\.name), ["Run", "Short Mix"])
        XCTAssertEqual(playlists.first?.id, "playlist-1")
        XCTAssertEqual(playlists.first?.owner, "demo")
        XCTAssertEqual(playlists.first?.songCount, 4)
        XCTAssertEqual(playlists.first?.coverArtID, "cover-1")
        XCTAssertEqual(transport.requests.last?.url?.lastPathComponent, "getPlaylists.view")
    }

    func testPlaylistDetailPreservesOrderAndPrefersAlbumID() async throws {
        let transport = RecordingTransport()
        transport.dataResponses["getPlaylist"] = Data(DemoMode.playlistPayloads["playlist-1"]!.utf8)

        let detail = try await makeClient(using: transport).playlist(id: "playlist-1")

        XCTAssertEqual(detail.playlist.name, "Run")
        XCTAssertEqual(detail.tracks.map(\.id), ["track-1", "track-2", "track-3", "track-4"])
        XCTAssertEqual(detail.tracks.first?.albumID, "album-1")

        let components = URLComponents(url: try XCTUnwrap(transport.requests.last?.url), resolvingAgainstBaseURL: false)
        let queryItems = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(queryItems["id"], "playlist-1")
    }
}
