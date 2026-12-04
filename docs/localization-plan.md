# Internationalization and localization plan

## Goal and terminology

Make wristonic ready for translation without changing playback, server compatibility, or existing saved settings, then ship a small set of well-tested languages.

- **Internationalization (i18n):** preparing code and layouts for different languages and regions.
- **Localization (l10n, lowercase L):** translating and adapting the app for a particular language/region.
- Language and region are separate: a person can use English with German number formatting, for example.

## Recommended approach

Use Apple's native **String Catalogs (`.xcstrings`)** and Foundation formatting APIs. Keep English as the source language. Follow the system's language selection initially; do not build an in-app language picker or custom translation framework.

The requested implementation includes the following language set:

| Language | Apple locale identifier | Scope |
| --- | --- | --- |
| Brazilian Portuguese | `pt-BR` | Brazilian usage |
| English | `en` | Source language and fallback |
| French | `fr` | General French |
| German | `de` | General German |
| Hindi | `hi` | Devanagari script |
| Italian | `it` | General Italian |
| Japanese | `ja` | Japanese |
| Korean | `ko` | Korean |
| Mandarin / Chinese | `zh-Hans` | Written Simplified Chinese; Traditional Chinese is not included |
| Russian | `ru` | Russian |
| Spanish | `es` | General Spanish, avoiding region-specific slang |

“Try any demo” was treated as pasted interface text, not a language. Mandarin is a spoken language; this implementation interprets the request as Simplified Chinese UI. Add `zh-Hant` separately if Traditional Chinese is also desired.

All requested languages receive complete app/complication catalogs. Linguistic review remains a release gate: automated validation and agent-written translations cannot certify native-speaker accuracy. Use pseudolocalization and a right-to-left test configuration to find layout problems even though no RTL language is in this set. Future languages should follow demand and available review capacity.

## Original repository findings (before implementation)

- This is a SwiftUI watchOS app targeting watchOS 10, with a separate WidgetKit complication extension.
- `wristonic.xcodeproj/project.pbxproj` already has English as the development language and enables a preference for String Catalogs. The watch target enables generated catalog symbols. No localization catalogs or `.lproj` directories were found.
- Many direct SwiftUI literals, such as `Text("Storage")`, are already compatible with automatic extraction. That does **not** cover all English strings: values passed through ordinary `String` properties, conditionals, helpers, and model properties require auditing.
- `Views/SharedViews.swift`, `Views/AlbumDetailView.swift`, and `Views/PlaylistsView.swift` construct English plurals by appending `s`.
- Playback durations are manually formatted in album details and now playing. Transfer-rate labels append `/s` in multiple places. Storage already uses `ByteCountFormatter` in some paths, while the cap uses a literal `GB` label.
- Sort-mode display names in `Models/DomainModels.swift` are plain English strings, separate from persisted raw values and Subsonic protocol values.
- User-facing errors appear in services and persistence, not just views. `DownloadState.errorMessage` is part of a Codable model, so already-rendered messages can outlive the language in which they were created.
- `Services/SubsonicClient.swift` supplies English `Unknown Artist`, `Unknown Album`, and `Unknown Track` fallbacks while parsing metadata; repository fallbacks also exist. These can enter cached/offline content.
- `WristonicWidgets/WristonicWidgets.swift` has its own user-facing text and needs resources in its own bundle.
- UI tests select controls using English label prefixes. CI currently builds the app and runs unit tests, not localized UI coverage.

## Phase 1 — Establish the localization foundation

### Tasks

- [ ] Add `wristonic Watch App/Localizable.xcstrings` with English as the source language.
- [ ] Add `WristonicWidgets/Localizable.xcstrings` for complication UI and configuration text.
- [ ] Verify resource membership for both targets. The watch app uses a filesystem-synchronized group; the widget uses explicit project entries, so check its resource build phase explicitly.
- [ ] Verify build-time extraction settings for both targets, build them, and inspect the resulting catalogs and bundled resources. Confirm compatibility with the watchOS 10 deployment target.
- [ ] Keep branding (`wristonic`/`Wristonic`) unchanged unless there is a deliberate branding decision. Do not create localized app display names merely to duplicate the brand. Audit Info.plist strings and use `InfoPlist.xcstrings` if there are localizable display names or usage descriptions to ship.
- [ ] Document coding and translation conventions below in contributor-facing documentation.

### Coding conventions

1. Keep straightforward SwiftUI text as localizable literals where possible. Use `LocalizedStringResource` or `LocalizedStringKey` for reusable app-owned labels; use `String(localized:)` when a concrete localized `String` is required, such as a `LocalizedError` description. Verify extraction rather than assuming an arbitrary string wrapper is recognized.
2. Use readable English source keys for ordinary UI. Disambiguate genuinely different meanings with context-specific keys/comments. Use generated catalog symbols where useful and supported, without making newer APIs a requirement for watchOS 10.
3. Do not convert arbitrary server/user strings into localization keys. Artist, album, track, playlist, and station names remain verbatim. Keep these separate from app-owned labels, including in reusable view APIs.
4. Localize whole messages with typed interpolation. Do not concatenate translated fragments or construct English suffixes. Translators must be able to reorder placeholders.
5. Add translator comments for ambiguous actions, technical terms, placeholders, and space constraints. Prefer concise but natural watch copy over arbitrary character limits.
6. Never translate protocol keys, enum raw values, identifiers, filenames, URLs, diagnostics, or persisted coding keys.
7. Resolve app-owned text at presentation time where practical. Do not persist translated UI labels as application state. Test locale-dependent formatting with an explicit locale where supported; a SwiftUI locale override alone does not necessarily change Foundation formatting or bundle language selection.

### Acceptance criteria

English behavior is unchanged. Both bundles contain their catalogs, direct SwiftUI strings extract correctly, and a small trial translation works in the app and complication.

## Phase 2 — Complete the app-owned string audit

### Tasks

- [ ] Audit all files in `wristonic Watch App/Views/`, including navigation titles, onboarding, setup validation, settings, empty states, progress states, confirmation dialogs, and button labels.
- [ ] Fix strings hidden behind ternaries, nil-coalescing fallbacks, computed `String` properties, and helper parameters. Examples include `PlayActionControl.title`, server-setup labels, and fallback navigation titles mixed with server-provided names.
- [ ] Localize `AlbumSortMode.displayName` and `ArtistAlbumSortMode.displayName` without changing raw values, Subsonic values, or existing Codable behavior.
- [ ] Audit app-defined errors in `Services/SubsonicClient.swift`, `Services/DownloadManager.swift`, `Services/PlaybackCoordinator.swift`, `Persistence/SettingsStore.swift`, and `Persistence/KeychainStore.swift`.
- [ ] Distinguish known app errors from opaque server error messages. Prefer localized explanations for known codes; retain server detail when useful without pretending it is translated. Keep detailed diagnostics available for troubleshooting.
- [ ] Audit `PlaybackCoordinator` for app-owned text exposed through system now-playing metadata, not only text visible in SwiftUI.
- [ ] Localize accessibility labels, hints, and values, including conditional playback/shuffle state. Give icon-only playback controls meaningful labels; do not reuse a sentence fragment just because its English wording happens to fit.
- [ ] Localize widget action text, configuration name where appropriate, and description in the widget bundle.

### Cached text and compatibility

- [ ] For new download failures, prefer a stable error code plus structured data, rendered into a localized message when shown. Preserve decoding of existing records and retain their legacy message as a fallback; an old cached message may remain in its original language.
- [ ] Move app-generated missing-metadata labels toward presentation-time fallbacks instead of writing localized placeholders into cached names. Choose an additive/backward-compatible missing-value representation or explicitly plan a cache migration before changing model optionality.
- [ ] Do not blindly replace cached strings equal to `Unknown Artist` or similar: they could be genuine server-provided names. Document the behavior for legacy cached placeholders.

### Acceptance criteria

Every app-owned user-facing string is accounted for, including errors and VoiceOver. Server content is preserved verbatim. Existing settings, downloads, and caches still decode successfully.

## Phase 3 — Plurals, formatting, and layout

### Tasks

- [ ] Replace suffix-based track/album counts with catalog plural variations. Cover every applicable plural category in each supported language, not just English `one` and `other`.
- [ ] Localize complete download-progress messages such as “3 of 12 downloaded,” with reorderable placeholders and count variation where required.
- [ ] Consolidate repeated presentation formatting in a small support file, for example `wristonic Watch App/Support/LocalizedFormatting.swift`. Keep this focused; it is not a new localization framework.
- [ ] Use Foundation locale-aware formatting for displayed numbers, percentages, storage sizes, and any user-visible dates. Preserve existing storage-cap semantics: do not silently change GB to GiB or alter the underlying byte calculation.
- [ ] Define a consistent compact playback-duration policy, including durations over one hour, and use a watchOS-10-compatible formatter. Consider a spoken duration for VoiceOver separately from the compact visual timer.
- [ ] Keep using locale-aware byte formatting where appropriate. For transfer rates, localize the entire rate presentation rather than hard-coding `/s` onto a formatted quantity.
- [ ] Treat release years as years, not grouped quantities; avoid turning `2026` into `2,026` during formatting cleanup.
- [ ] Preserve existing locale-aware client-side name comparisons. Check accented and non-Latin names; server-side album ordering remains under the server's control.
- [ ] Audit leading/trailing alignment, overlays, and SF Symbol directionality in right-to-left layouts. Review playback controls deliberately: not every media symbol should mirror.
- [ ] Test long labels on the smallest supported watch screen. Prefer sensible wrapping and flexible layouts over excessive font shrinking or cryptic abbreviations.
- [ ] Check bidirectional display of server addresses, usernames, and mixed-script music metadata in right-to-left UI. Do not alter underlying values to fix presentation.

### Acceptance criteria

Counts render correctly for representative plural categories. Regional formatting is appropriate, timers remain legible, and expanded/RTL text does not hide essential actions.

## Phase 4 — Add and review the requested translations

### Tasks

- [x] Add catalogs for the eleven requested languages listed above.
- [ ] Obtain fluent-speaker review for every language before treating translations as linguistically certified.
- [ ] Build a short glossary for recurring terms: Download, Saved, Offline Only, Pin, Shuffle, Repeat, Server, and Internet Radio. Explain what pinning means in this app.
- [ ] Provide screenshots/context and placeholder descriptions to translators. Note watch-sized space constraints.
- [ ] Use Xcode localization export/import (`.xcloc`) for external reviewers, or direct catalog editing for a small contributor workflow. Do not introduce a hosted translation platform until collaboration justifies it.
- [ ] Have a fluent reviewer check translation quality and actual screens. Machine translation may be a draft, not a release-quality review.
- [ ] Review every complication family, system error presentation, and accessibility state in that language.
- [ ] Confirm English fallback for unsupported languages and deliberately missing test translations. Do not advertise an incomplete language as fully supported.

### Acceptance criteria

Every advertised language has reviewed app and widget translations, including plural forms, and is verified on a simulator/device rather than only in the catalog editor.

## Phase 5 — Regression tests and release workflow

### Tasks

- [ ] Give important controls stable, nonlocalized accessibility identifiers. Refactor `wristonic Watch AppUITests/wristonic_Watch_AppUITests.swift` away from English label-prefix selectors; retain separate assertions that verify translated text.
- [ ] Reuse `WRISTONIC_DEMO_MODE` and `WRISTONIC_PRESEED_DOWNLOADS` for deterministic navigation/screenshots without a live server.
- [ ] Add focused localization/formatting tests: counts such as 0, 1, 2, 5, 11, and 21 as relevant to the chosen language; progress placeholders; storage; duration boundaries; and known errors. Test actual bundle language selection for strings, not only a formatter's locale.
- [ ] Add backward-compatibility tests for existing persisted settings, legacy download errors, and any missing-metadata representation changes.
- [ ] Add an Xcode test configuration or launch-argument setup for language and region. Start with English and the first translation; add regional-override and RTL/pseudolocalization smoke coverage where feasible.
- [ ] Manually check onboarding, browsing, album/playlist details, downloads, player, settings, and complications on the smallest supported watch size. Include Dynamic Type and VoiceOver checks.
- [ ] Extend `.github/workflows/ci.yml` with bounded localized smoke coverage once stable; do not immediately multiply the entire suite across every language and device.
- [ ] Check catalog validity, expected supported-language coverage, placeholder consistency, and untranslated/review-needed/stale entries. Use extraction/build validation plus catalog review; avoid a blanket “no string literals in Swift” lint rule.
- [ ] Document how to add a language and how reviewers approve it. Review catalog changes whenever user-facing copy changes.
- [ ] Localize App Store description, keywords, release notes, and screenshots separately in App Store Connect. Confirm advertised language support matches the app. Privacy/support content can be translated as a separate follow-up with appropriate review.

### Release definition of done

- Both app and complication bundles contain the intended localizations.
- No untranslated app-owned text remains for advertised languages, apart from explicitly preserved branding, server content, and documented legacy cached messages.
- Plurals, placeholders, regional formatting, fallback, and persisted-data compatibility are tested.
- No essential action is clipped or inaccessible on the smallest supported watch.
- At least one fluent reviewer has approved each released translation.

## Suggested pull-request sequence

1. **Foundation and test selectors:** catalogs, target wiring, conventions, stable accessibility identifiers, extraction verification. English only.
2. **UI and accessibility migration:** view strings, reusable labels, sort display names, widget copy.
3. **Errors and cached placeholders:** structured error presentation, missing-metadata strategy, compatibility tests.
4. **Plural/format/layout cleanup:** shared formatters, plural variations, pseudolocalization and RTL review.
5. **First language and release readiness:** reviewed translation, localized smoke tests, CI checks, contributor workflow, store assets.

Do not declare localization complete merely because all extracted catalog entries have translations: runtime strings, persisted messages, formatting, accessibility, and layout need separate verification.

## Implementation notes

- Catalogs now cover the complete requested language set in both app and complication bundles. Swift/XCTest `LocalizationCatalogTests` validates language coverage, plural categories, translation state, placeholder types/positions, and compiler-extracted strings for omissions. Source catalogs and extraction snapshots are bundled as unit-test fixtures during the normal test build. CI runs catalog checks, runtime unit tests, and the localized UI smoke test in the same test invocation; no Python script or separate localization CI step is needed.
- View helpers distinguish localized app labels from verbatim server metadata. Missing artist/album/track/playlist/station names are stored as empty metadata and localized at presentation time, without changing the Codable schema or rewriting legitimate names. Legacy cached English placeholders are preserved.
- Known download/storage/Subsonic failures persist stable codes and optional detail, not rendered translations. Legacy and opaque server/system messages remain verbatim. Optional fields keep old records decodable.
- Playback timers use localized, zero-padded `mm:ss` or `hh:mm:ss` presentation. Storage caps keep their existing byte semantics; only displayed numbers and labels are localized.
- UI tests use stable identifiers. The localized demo smoke test launches all eleven languages with a separate region setting and attaches playlist screenshots for review. Unit tests check bundled app/widget translations, plural selection, reordered progress, timer boundaries, metadata, and old persisted records.
- Verified with Xcode 27.2: generic watchOS and watchOS Simulator builds, compiler-extraction/catalog validation, **111 passing unit tests**, and the **multilingual UI smoke test** in a single test invocation. The localized demo test exercised all eleven languages on an Apple Watch SE 3 (40 mm) simulator. Playlist screenshots were inspected; action-label spacing was adjusted so Portuguese and Spanish verbs wrap naturally rather than hyphenating.
- Still requires human review: fluent translation approval, broad visual review (especially setup/error screens and every complication family), VoiceOver/Dynamic Type, pseudolocalization/RTL, and localized App Store assets. These are not claimed complete by a passing build or catalog validator.
