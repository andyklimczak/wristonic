import XCTest

final class wristonic_Watch_AppUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testBrowseArtistsAndAlbumsInDemoMode() throws {
        let app = launchDemo()
        tap("library.artists", in: app)
        tap("artist.artist-1", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["album.album-1"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testBrowsePlaylistsInDemoMode() throws {
        let app = launchDemo()
        tap("library.playlists", in: app)
        tap("playlist.playlist-1", in: app)
        XCTAssertTrue(app.buttons["media.play"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSettingsDownloadsScreenShowsSeededAlbum() throws {
        let app = launchDemo(preseedDownloads: true)
        tap("library.settings", in: app)
        tap("settings.storage", in: app)
        tap("storage.downloads", in: app)
        XCTAssertTrue(app.staticTexts["Analog Dawn"].waitForExistence(timeout: 5))
    }

    /// Run on a 40 mm Watch. Attachments provide a reviewable screenshot per language.
    @MainActor
    func testLocalizedDemoNavigation() throws {
        let cases: [(String, String, String)] = [
            ("en", "Artists", "Play Playlist"),
            ("pt-BR", "Artistas", "Reproduzir playlist"),
            ("fr", "Artistes", "Lire la playlist"),
            ("de", "Interpreten", "Playlist abspielen"),
            ("hi", "कलाकार", "प्लेलिस्ट चलाएँ"),
            ("it", "Artisti", "Riproduci playlist"),
            ("ja", "アーティスト", "プレイリストを再生"),
            ("ko", "아티스트", "플레이리스트 재생"),
            ("zh-Hans", "艺人", "播放此列表"),
            ("ru", "Исполнители", "Слушать плейлист"),
            ("es", "Artistas", "Reproducir lista")
        ]
        for (language, artists, play) in cases {
            let app = launchDemo(language: language)
            let artistsButton = app.buttons["library.artists"]
            XCTAssertTrue(artistsButton.waitForExistence(timeout: 5), language)
            XCTAssertTrue(artistsButton.label.contains(artists), "\(language): \(artistsButton.label)")
            tap("library.playlists", in: app)
            tap("playlist.playlist-1", in: app)
            let playButton = app.buttons["media.play"]
            XCTAssertTrue(playButton.waitForExistence(timeout: 5), language)
            XCTAssertEqual(playButton.label, play, language)
            // User/server content must not become a localization key.
            XCTAssertTrue(app.staticTexts["Run"].exists, language)
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "playlist-\(language)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            app.terminate()
        }
    }

    @MainActor
    private func launchDemo(language: String = "en", preseedDownloads: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["WRISTONIC_DEMO_MODE"] = "1"
        if preseedDownloads { app.launchEnvironment["WRISTONIC_PRESEED_DOWNLOADS"] = "1" }
        // Deliberately keep a distinct region to exercise language/region independence.
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", "de_DE"]
        app.launch()
        return app
    }

    @MainActor
    private func tap(_ identifier: String, in app: XCUIApplication, timeout: TimeInterval = 8) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let target = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
            if target.exists && target.isHittable {
                target.tap()
                return
            }
            app.swipeUp()
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTFail("Control \(identifier) was not hittable.\n\(app.debugDescription)")
    }
}
