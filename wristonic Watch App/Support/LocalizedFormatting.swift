import Foundation

/// Presentation only: never use these strings as identifiers or persist them as state.
enum LocalizedFormatting {
    static func tracks(_ count: Int, bundle: Bundle = .main, locale: Locale = .current) -> String {
        String(localized: "\(count) tracks", bundle: bundle, locale: locale,
               comment: "Track count. Use the language's plural rules.")
    }

    static func albums(_ count: Int, bundle: Bundle = .main, locale: Locale = .current) -> String {
        String(localized: "\(count) albums", bundle: bundle, locale: locale,
               comment: "Album count. Use the language's plural rules.")
    }

    static func downloadProgress(_ completed: Int, total: Int, bundle: Bundle = .main, locale: Locale = .current) -> String {
        String(localized: "\(completed) of \(total) downloaded", bundle: bundle, locale: locale,
               comment: "Completed count followed by total count; placeholders may be reordered.")
    }

    static func transferRate(_ bytesPerSecond: Double) -> String {
        let quantity = ByteCountFormatter.string(fromByteCount: Int64(max(0, bytesPerSecond)), countStyle: .file)
        return String(localized: "\(quantity)/s", comment: "Download rate. Placeholder is a localized byte quantity, e.g. 2 MB.")
    }

    static func duration(_ seconds: TimeInterval, locale: Locale = .current) -> String {
        guard seconds.isFinite else { return "–:––" }
        let formatter = DateComponentsFormatter()
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        formatter.calendar = calendar
        formatter.allowedUnits = seconds >= 3600 ? [.hour, .minute, .second] : [.minute, .second]
        formatter.unitsStyle = .positional
        formatter.zeroFormattingBehavior = .pad
        return formatter.string(from: max(0, seconds.rounded(.down))) ?? "–:––"
    }
}
