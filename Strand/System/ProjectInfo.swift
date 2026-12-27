import Foundation

/// Current project links. Keep the original project and protocol work credited separately.
enum ProjectInfo {
    static let appName = "noopU"
    static let tagline = "Your strap. Your data. On your device."
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "13.0.0"
    static let home = URL(string: "https://github.com/UtkuDenizAltiok/noopU")!
    static let support = home.appendingPathComponent("blob/main/SUPPORT.md")

    /// Open-source reverse-engineering this is built on.
    static let attributions: [(repo: String, note: String)] = [
        ("ryanbr/noop", "Original NOOP 12.0.0"),
        ("johnmiddleton12/my-whoop", "WHOOP 4.0 BLE protocol"),
        ("b-nnett/goose", "WHOOP 5.0 BLE protocol"),
    ]
}
