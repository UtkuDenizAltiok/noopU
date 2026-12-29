import AppKit

// Screen the three single-line labels with the standard headline size. Reserve the icon,
// padding and page margins separately. The simulator remains the final layout check.
let url = URL(fileURLWithPath: "Strand/Resources/Localizable.xcstrings")
let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
let entries = root["strings"] as! [String: [String: Any]]
let labels = [entries["Create full report"] != nil ? "Create full report" : "Make the developer file", "Share check-in summary",
              entries["Answer now"] != nil ? "Answer now" : "Answer this morning's check-in"]
let font = NSFont.systemFont(ofSize: 17, weight: .semibold)
let locales = ["en", "de", "es", "fr", "it", "pl", "pt-PT", "ru", "zh-Hans", "zh-Hant"]
var failures = 0
for key in labels {
    let translations = entries[key]!["localizations"] as! [String: [String: Any]]
    for language in locales {
        let unit = translations[language]!["stringUnit"] as! [String: Any]
        let label = unit["value"] as! String
        let width = (label as NSString).size(withAttributes: [.font: font]).width
        if width > 211 {
            print(language, Int(width.rounded(.up)), key)
            failures += 1
        }
    }
}
print("Single-line check", labels.count * locales.count, "labels,", failures, "over budget")
if failures > 0 { exit(1) }
