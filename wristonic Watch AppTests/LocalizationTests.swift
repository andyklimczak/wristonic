import XCTest
@testable import wristonic_Watch_App

@MainActor
final class LocalizationTests: XCTestCase {
    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"), language)
        return try XCTUnwrap(Bundle(path: path))
    }

    func testEveryLanguageIsBundledAndResolvesStrings() throws {
        let expectations = [
            "en": "Settings", "pt-BR": "Ajustes", "fr": "Réglages", "de": "Einstellungen",
            "hi": "सेटिंग्ज़", "it": "Impostazioni", "ja": "設定", "ko": "설정",
            "zh-Hans": "设置", "ru": "Настройки", "es": "Ajustes"
        ]
        for (language, expected) in expectations {
            let localized = try bundle(language)
            XCTAssertEqual(localized.localizedString(forKey: "Settings", value: nil, table: nil), expected, language)
            XCTAssertFalse(localized.localizedString(forKey: "Unknown Track", value: nil, table: nil).isEmpty)
        }
    }

    func testEnglishAndRussianPluralRules() throws {
        let en = try bundle("en")
        XCTAssertEqual(LocalizedFormatting.tracks(0, bundle: en, locale: Locale(identifier: "en_US")), "0 tracks")
        XCTAssertEqual(LocalizedFormatting.tracks(1, bundle: en, locale: Locale(identifier: "en_US")), "1 track")
        XCTAssertEqual(LocalizedFormatting.albums(2, bundle: en, locale: Locale(identifier: "en_US")), "2 albums")
        let ru = try bundle("ru")
        for (count, expected) in [0: "0 треков", 1: "1 трек", 2: "2 трека", 5: "5 треков", 11: "11 треков", 21: "21 трек"] {
            XCTAssertEqual(LocalizedFormatting.tracks(count, bundle: ru, locale: Locale(identifier: "ru_RU")), expected)
        }
        XCTAssertEqual(LocalizedFormatting.albums(22, bundle: ru, locale: Locale(identifier: "ru_RU")), "22 альбома")
    }

    func testSingularAndPluralSamplesAcrossLanguages() throws {
        let cases = [
            ("pt-BR", "1 faixa", "2 faixas"), ("fr", "1 piste", "2 pistes"),
            ("de", "1 Titel", "2 Titel"), ("hi", "1 ट्रैक", "2 ट्रैक"),
            ("it", "1 brano", "2 brani"), ("es", "1 pista", "2 pistas")
        ]
        for (language, singular, plural) in cases {
            let localized = try bundle(language)
            let locale = Locale(identifier: language)
            XCTAssertEqual(LocalizedFormatting.tracks(1, bundle: localized, locale: locale), singular, language)
            XCTAssertEqual(LocalizedFormatting.tracks(2, bundle: localized, locale: locale), plural, language)
        }
    }

    func testEastAsianCountersAndReorderedProgress() throws {
        let ja = try bundle("ja")
        XCTAssertEqual(LocalizedFormatting.tracks(2, bundle: ja, locale: Locale(identifier: "ja_JP")), "2曲")
        XCTAssertEqual(LocalizedFormatting.downloadProgress(3, total: 12, bundle: ja, locale: Locale(identifier: "ja_JP")), "12曲中3曲ダウンロード済み")
        let zh = try bundle("zh-Hans")
        XCTAssertEqual(LocalizedFormatting.albums(1, bundle: zh, locale: Locale(identifier: "zh_CN")), "1 张专辑")
        let ko = try bundle("ko")
        XCTAssertEqual(LocalizedFormatting.tracks(2, bundle: ko, locale: Locale(identifier: "ko_KR")), "트랙 2개")
    }

    func testCompactDurations() {
        let locale = Locale(identifier: "en_US")
        XCTAssertEqual(LocalizedFormatting.duration(-1, locale: locale), "00:00")
        XCTAssertEqual(LocalizedFormatting.duration(65.9, locale: locale), "01:05")
        XCTAssertEqual(LocalizedFormatting.duration(3601, locale: locale), "01:00:01")
        XCTAssertEqual(LocalizedFormatting.duration(.infinity, locale: locale), "–:––")
    }

    func testLegacyDownloadStateDecodesWithoutErrorCode() throws {
        let json = Data(#"{"status":"failed","progress":0,"errorMessage":"Legacy server detail"}"#.utf8)
        let state = try JSONDecoder().decode(DownloadState.self, from: json)
        XCTAssertNil(state.errorCode)
        XCTAssertEqual(state.localizedErrorMessage, "Legacy server detail")
        XCTAssertEqual(try JSONDecoder().decode(DownloadState.self, from: JSONEncoder().encode(state)), state)
    }

    func testKnownDownloadErrorsPersistIdentityNotTranslation() throws {
        let state = DownloadState.failure(DownloadError.storageCapExceeded)
        XCTAssertEqual(state.errorCode, "storageCapExceeded")
        XCTAssertNil(state.errorMessage)
        let decoded = try JSONDecoder().decode(DownloadState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(decoded.localizedErrorMessage, DownloadError.storageCapExceeded.errorDescription)
        let serverError = DownloadState.failure(SubsonicClientError.server("Server detail"))
        XCTAssertEqual(serverError.localizedErrorMessage, "Server detail")
        let missing = DownloadState.failure(SubsonicClientError.missingPayload("album"))
        let restored = try JSONDecoder().decode(DownloadState.self, from: JSONEncoder().encode(missing))
        XCTAssertEqual(restored.errorCode, "missingPayload")
        XCTAssertEqual(restored.errorDetail, "album")
        XCTAssertNil(restored.errorMessage)
        XCTAssertEqual(restored.localizedErrorMessage, SubsonicClientError.missingPayload("album").errorDescription)
    }

    func testMetadataIsNeverUsedAsTranslationKeyOrPersistedAsLocalizedFallback() throws {
        let realName = ArtistSummary(id: "1", name: "Settings", albumCount: 1)
        XCTAssertEqual(realName.displayName, "Settings")
        let legacyName = ArtistSummary(id: "2", name: "Unknown Artist", albumCount: 0)
        XCTAssertEqual(legacyName.displayName, "Unknown Artist")
        let missing = ArtistSummary(id: "3", name: "", albumCount: 0)
        XCTAssertFalse(missing.displayName.isEmpty)
        let decoded = try JSONDecoder().decode(ArtistSummary.self, from: JSONEncoder().encode(missing))
        XCTAssertEqual(decoded.name, "")
    }

    func testWidgetLocalizationsAreBundled() throws {
        let plugins = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let url = plugins.appendingPathComponent("WristonicWidgetsExtension.appex")
        let widget = try XCTUnwrap(Bundle(url: url))
        for language in ["en", "pt-BR", "fr", "de", "hi", "it", "ja", "ko", "zh-Hans", "ru", "es"] {
            let path = try XCTUnwrap(widget.path(forResource: language, ofType: "lproj"), language)
            let localized = try XCTUnwrap(Bundle(path: path))
            let value = localized.localizedString(forKey: "Open Wristonic", value: nil, table: nil)
            XCTAssertFalse(value.isEmpty)
            if language != "en" { XCTAssertNotEqual(value, "Open Wristonic", language) }
        }
    }
}
