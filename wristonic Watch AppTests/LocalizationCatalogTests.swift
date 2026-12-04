import Foundation
import XCTest

/// Validates source catalogs and compiler extraction, alongside the runtime
/// localization tests. Fixtures are copied into this test bundle at build time;
/// the Watch never needs access to a checkout or DerivedData on the host Mac.
final class LocalizationCatalogTests: XCTestCase {
    func testAppCatalogIsCompleteAndWellFormed() throws {
        try assertValidCatalog("app")
    }

    func testWidgetCatalogIsCompleteAndWellFormed() throws {
        try assertValidCatalog("widget")
    }

    func testEveryCompilerExtractedStringIsInItsCatalog() throws {
        for target in ["app", "widget"] {
            let directory = try fixtureDirectory(target)
            let enumerator = try XCTUnwrap(FileManager.default.enumerator(
                at: directory, includingPropertiesForKeys: nil
            ))
            let files = enumerator.compactMap { $0 as? URL }
                .filter { $0.pathExtension == "stringsdata" }
            XCTAssertFalse(files.isEmpty, "Missing compiler extraction for \(target)")

            var keys: Set<String> = []
            for file in files.sorted(by: { $0.path < $1.path }) {
                let extraction = try JSONDecoder().decode(ExtractedStrings.self, from: Data(contentsOf: file))
                keys.formUnion(extraction.tables["Localizable", default: []].map(\.key))
            }
            XCTAssertFalse(keys.isEmpty, "No localizable strings extracted for \(target)")
            let catalog = try loadCatalog(target)
            XCTAssertEqual(catalog.missingKeys(from: keys), [],
                           "\(target): compiler-extracted strings missing from the catalog")
        }
    }

    func testValidatorRejectsMissingLanguagesAndUnexpectedExclusions() {
        var catalog = sampleCatalog()
        catalog.strings["Value %lld"]?.localizations?.removeValue(forKey: "de")
        XCTAssertTrue(CatalogValidation.errors(in: catalog).contains { $0.contains("languages differ") })

        catalog = sampleCatalog()
        catalog.strings["Value %lld"]?.shouldTranslate = false
        XCTAssertTrue(CatalogValidation.errors(in: catalog).contains { $0.contains("unexpected translation exclusion") })
        catalog.strings = ["wristonic": .init(shouldTranslate: false)]
        XCTAssertTrue(CatalogValidation.errors(in: catalog).isEmpty)
    }

    func testValidatorRejectsMissingPluralCategories() {
        var catalog = sampleCatalog()
        catalog.strings["Value %lld"]?.localizations?["ru"] = .init(variations: [
            "plural": ["one": .init(stringUnit: .init(state: "translated", value: "Значение %lld"))]
        ])
        XCTAssertTrue(CatalogValidation.errors(in: catalog).contains { $0.contains("incomplete plural categories") })
    }

    func testValidatorRejectsEmptyUnfinishedAndIncorrectlyFormattedTranslations() {
        for translation in [
            CatalogTranslation(stringUnit: .init(state: "translated", value: "  ")),
            CatalogTranslation(stringUnit: .init(state: "needs_review", value: "Wert %lld")),
            CatalogTranslation(stringUnit: .init(state: "translated", value: "Wert %@")),
            CatalogTranslation()
        ] {
            var catalog = sampleCatalog()
            catalog.strings["Value %lld"]?.localizations?["de"] = translation
            XCTAssertFalse(CatalogValidation.errors(in: catalog).isEmpty)
        }
    }

    func testPlaceholderValidationAllowsReorderingAndEscapedPercentSigns() {
        XCTAssertEqual(CatalogValidation.placeholders(in: "%lld of %@"),
                       CatalogValidation.placeholders(in: "%2$@ %% %1$lld"))
        XCTAssertNotEqual(CatalogValidation.placeholders(in: "%lld"),
                          CatalogValidation.placeholders(in: "%@"))
        XCTAssertNotEqual(CatalogValidation.placeholders(in: "%@"),
                          CatalogValidation.placeholders(in: "%2$@"))
        XCTAssertNotEqual(CatalogValidation.placeholders(in: "%@"),
                          CatalogValidation.placeholders(in: "%1$@ %1$@"))
    }

    func testExtractionValidationRejectsAnUncatalogedString() {
        XCTAssertEqual(sampleCatalog().missingKeys(from: ["Value %lld", "New label"]), ["New label"])
    }

    private func assertValidCatalog(_ target: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let errors = CatalogValidation.errors(in: try loadCatalog(target))
        XCTAssertTrue(errors.isEmpty, "\(target):\n\(errors.joined(separator: "\n"))", file: file, line: line)
    }

    private func fixtureDirectory(_ target: String) throws -> URL {
        let resources = try XCTUnwrap(Bundle(for: LocalizationCatalogTests.self).resourceURL)
        let directory = resources.appendingPathComponent("LocalizationValidation/\(target)", isDirectory: true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path), "Missing fixtures for \(target)")
        return directory
    }

    private func loadCatalog(_ target: String) throws -> SourceCatalog {
        let url = try fixtureDirectory(target).appendingPathComponent("catalog.json")
        return try JSONDecoder().decode(SourceCatalog.self, from: Data(contentsOf: url))
    }

    private func sampleCatalog() -> SourceCatalog {
        let localizations = Dictionary(uniqueKeysWithValues: CatalogValidation.languages.map {
            ($0, CatalogTranslation(stringUnit: .init(state: "translated", value: "Value %lld")))
        })
        return SourceCatalog(sourceLanguage: "en", strings: ["Value %lld": .init(localizations: localizations)])
    }
}

private struct SourceCatalog: Decodable {
    var sourceLanguage: String
    var strings: [String: CatalogEntry]

    func missingKeys(from extracted: Set<String>) -> Set<String> {
        extracted.subtracting(strings.keys)
    }
}

private struct CatalogEntry: Decodable {
    var shouldTranslate: Bool? = nil
    var localizations: [String: CatalogTranslation]? = nil
}

private struct CatalogTranslation: Decodable {
    var stringUnit: CatalogStringUnit? = nil
    var variations: [String: [String: CatalogTranslation]]? = nil
}

private struct CatalogStringUnit: Decodable {
    var state: String
    var value: String
}

private struct ExtractedStrings: Decodable {
    var tables: [String: [ExtractedString]]

    struct ExtractedString: Decodable {
        var key: String
    }
}

private enum CatalogValidation {
    static let languages: Set<String> = ["en", "pt-BR", "fr", "de", "hi", "it", "ja", "ko", "zh-Hans", "ru", "es"]
    static let pluralCategories: [String: Set<String>] = [
        "en": ["one", "other"], "de": ["one", "other"], "hi": ["one", "other"],
        "pt-BR": ["one", "many", "other"], "fr": ["one", "many", "other"],
        "it": ["one", "many", "other"], "es": ["one", "many", "other"],
        "ja": ["other"], "ko": ["other"], "zh-Hans": ["other"],
        "ru": ["one", "few", "many", "other"]
    ]

    struct Argument: Hashable {
        let position: Int
        let type: String
    }

    // Ignore escaped %% and preserve each argument's position, type and count.
    // Flags/width/precision do not change the argument's type.
    private static let format = try! NSRegularExpression(
        pattern: #"%%|%(?:(\d+)\$)?[-+#0 ']*(?:\d+)?(?:\.\d+)?(hh|ll|h|l|L|z|j|t|q)?([@diuoxXfFeEgGaAcCsSpn])"#
    )

    static func placeholders(in value: String) -> [Argument: Int] {
        let string = value as NSString
        var arguments: [Argument: Int] = [:]
        var nextPosition = 1
        for match in format.matches(in: value, range: NSRange(location: 0, length: string.length)) {
            if string.substring(with: match.range) == "%%" { continue }
            let position: Int
            if match.range(at: 1).location != NSNotFound {
                position = Int(string.substring(with: match.range(at: 1)))!
            } else {
                position = nextPosition
                nextPosition += 1
            }
            let length = match.range(at: 2).location == NSNotFound ? "" : string.substring(with: match.range(at: 2))
            let type = length + string.substring(with: match.range(at: 3))
            arguments[Argument(position: position, type: type), default: 0] += 1
        }
        return arguments
    }

    static func errors(in catalog: SourceCatalog) -> [String] {
        var errors: [String] = []
        if catalog.sourceLanguage != "en" { errors.append("Source language must remain en") }
        for (key, entry) in catalog.strings.sorted(by: { $0.key < $1.key }) {
            if entry.shouldTranslate == false {
                if key.lowercased() != "wristonic" { errors.append("\(key): unexpected translation exclusion") }
                continue
            }
            let localizations = entry.localizations ?? [:]
            if Set(localizations.keys) != languages {
                let difference = Set(localizations.keys).symmetricDifference(languages).sorted()
                errors.append("\(key): languages differ: \(difference)")
            }
            for (language, translation) in localizations.sorted(by: { $0.key < $1.key }) {
                validate(translation, key: key, language: language, label: "\(key) [\(language)]", errors: &errors)
            }
        }
        return errors
    }

    private static func validate(_ translation: CatalogTranslation, key: String, language: String,
                                 label: String, errors: inout [String]) {
        let variations = translation.variations ?? [:]
        if let plural = variations["plural"], Set(plural.keys) != pluralCategories[language] {
            errors.append("\(label): incomplete plural categories")
        }
        if let unit = translation.stringUnit {
            if unit.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || unit.state != "translated" {
                errors.append("\(label): empty or unfinished translation")
            }
            if placeholders(in: unit.value) != placeholders(in: key) {
                errors.append("\(label): placeholder mismatch in \(unit.value)")
            }
        } else if variations.values.allSatisfy(\.isEmpty) {
            errors.append("\(label): no strings")
        }
        for (kind, choices) in variations.sorted(by: { $0.key < $1.key }) {
            for (choice, child) in choices.sorted(by: { $0.key < $1.key }) {
                validate(child, key: key, language: language, label: "\(label) \(kind).\(choice)", errors: &errors)
            }
        }
    }
}
