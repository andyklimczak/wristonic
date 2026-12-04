# Maintaining localizations

wristonic uses native Xcode String Catalogs for English (`en`), Brazilian Portuguese (`pt-BR`), French (`fr`), German (`de`), Hindi (`hi`), Italian (`it`), Japanese (`ja`), Korean (`ko`), Simplified Chinese (`zh-Hans`), Russian (`ru`), and Spanish (`es`). English is the source/fallback. Language follows the system; region-based formatting is independent. “Mandarin” is represented by written Simplified Chinese, not Traditional Chinese.

## Where to edit

- App: `wristonic Watch App/Localizable.xcstrings`
- Complications: `WristonicWidgets/Localizable.xcstrings`
- Shared presentation formatting: `wristonic Watch App/Support/LocalizedFormatting.swift`
- Rollout/review checklist: [localization-plan.md](localization-plan.md)

Open the catalogs in Xcode, or export/import localizations through **Product → Export/Import Localizations** (`.xcloc`). No translation service account is required. Do not add another runtime localization library.

## Coding rules

- Keep simple SwiftUI labels as literals (`Text("Storage")`). Use `LocalizedStringKey` for reusable app-owned labels and `String(localized:)` when an actual localized `String` is needed. The compiler must be able to extract the literal.
- Interpolate complete messages. Never append English plural suffixes, translate fragments, or construct keys at runtime. Counts belong in catalog plural variations.
- Artist, album, track, playlist, and station names are **data**, not localization keys. Display them verbatim with `Text(string)`; use model display properties for missing-metadata fallbacks. Never persist a localized fallback into library metadata.
- Preserve protocol values, Codable/raw enum values, identifiers, URL schemes, and filenames. Accessibility identifiers are stable, untranslated test hooks.
- Do not persist localized app error text. Extend the stable error-code representation for known download errors; preserve opaque server/system details and backward decoding.
- Add comments describing placeholders and ambiguous actions. Product branding remains unchanged.
- Keep watch labels concise but natural. Prefer wrapping and flexible layouts to extreme font scaling. Check the 40 mm Watch and larger accessibility text sizes.

## Glossary for reviewers

| English term | Meaning |
| --- | --- |
| Download | Save music files to the Watch for offline playback, not transfer them elsewhere |
| Saved | Locally stored download content |
| Offline Only | Restrict playback/browsing to available offline data |
| Pin / Unpin | Protect an album from automatic storage eviction / remove that protection; does not change its ordering |
| Shuffle | Randomize playback order |
| Random | Random album list ordering in library browsing |
| Repeat Album / Playlist | Repeat the current album or playlist; label includes its current on/off state |
| Storage Cap | Configured local storage limit; existing GB conversion is unchanged |
| Internet Radio | Server-provided online radio streams |
| Clear Server | Remove saved server configuration, downloads, and cached data from this Watch |

## Validate changes

Catalog validation is part of the ordinary Swift/XCTest suite, not a separate script or CI step:

```sh
xcodebuild -project wristonic.xcodeproj -scheme 'wristonic Watch App' \
  -destination 'platform=watchOS Simulator,name=Apple Watch SE 3 (40mm)' \
  -only-testing:'wristonic Watch AppTests' \
  test
```

`LocalizationCatalogTests` checks both source catalogs for language coverage, plural categories, translation state, and placeholder types/positions. It also compares the catalogs against the compiler's extracted strings. The unit-test target's **Copy Localization Test Fixtures** build phase copies the current source catalogs and compiler output into the test bundle as data; all validation runs in Swift. Nothing is copied into the shipping app or complication bundle, and the tests do not rely on the Watch being able to read a checkout or DerivedData on the host Mac. Missing fixtures/extraction fail the tests rather than silently skipping coverage.

`LocalizationTests` checks actual bundle lookup, plurals, formatting, and persistence compatibility. CI runs these unit tests and the localized UI smoke test in the same **Run tests** invocation and saves one result bundle. The UI test `wristonic_Watch_AppUITests/testLocalizedDemoNavigation` launches deterministic demo content in every supported language with German regional formatting. It verifies translated controls and retains screenshots in the `.xcresult` bundle. Demo metadata is intentionally not translated. Existing navigation tests also use stable identifiers rather than English labels.

In Xcode's Run scheme, use **Application Language**, **Application Region**, and pseudolanguage options to review longer strings and RTL layouts. A SwiftUI preview locale alone does not test bundle language selection. Test all complication families separately on a face, and verify VoiceOver labels and Dynamic Type.

## Adding/changing a language

1. Add the language to the project and **both** catalogs.
2. Translate every entry and required plural category; preserve placeholder types and positions. `%1$lld` and `%2$lld` allow a translator to reorder two integer arguments. `GB` labels may be adapted to local conventions, but do not change the stored byte limit.
3. Update supported languages/plural requirements in `wristonic Watch AppTests/LocalizationCatalogTests.swift` and the bundle/UI test cases.
4. Build and run catalog validation, unit tests, and the localized demo test on a small Watch.
5. Have a fluent reviewer check the glossary, messages in context, screenshots, plural forms, and spoken accessibility output. Marking an entry `translated` means the resource exists, **not** that it has been independently reviewed.
6. Update App Store text/screenshots separately; do not advertise unreviewed translations as professionally certified.

The current translations were authored with attention to context and checked structurally/runtime-wise, but no independent fluent-speaker review is implied. See the remaining release gates in the plan.
