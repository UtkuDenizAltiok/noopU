#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import StrandDesign

/// Measure the actual opaque fills and labels in both appearances. Use fixed
/// RGB test vectors around the black/white boundary as well as the built-ins.
final class FilledButtonContrastTests: XCTestCase {
    private func luminance(_ color: Color) throws -> Double {
        let c = try XCTUnwrap(NSColor(color).usingColorSpace(.sRGB))
        func linear(_ value: CGFloat) -> Double {
            let v = Double(value)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
    }

    func testPrimaryAndDestructiveLabelContrast() throws {
        let old = (StrandPalette.accentChoice, StrandPalette.customAccentHex, StrandPalette.chartStyle)
        defer { (StrandPalette.accentChoice, StrandPalette.customAccentHex, StrandPalette.chartStyle) = old }
        var mint = [Double]()
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            var result: Result<Void, Error>?
            appearance.performAsCurrentDrawingAppearance {
                result = Result {
                    func check(_ kind: NoopButtonKind, _ description: String) throws {
                        let button = NoopButtonAppearance(kind)
                        let a = try self.luminance(XCTUnwrap(button.fill))
                        let b = try self.luminance(button.label)
                        if description == "mint" { mint.append(a) }
                        let ratio = (max(a, b) + 0.05) / (min(a, b) + 0.05)
                        XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(name) \(description)")
                    }
                    for accent in AccentColor.allCases {
                        StrandPalette.accentChoice = accent
                        if accent == .custom {
                            for hex in ["#000000", "#FFFFFF", "#757575", "#767676", "#777777",
                                        "#FF00FF", "#FFFF00", "#149A78", "#0000FF"] {
                                StrandPalette.customAccentHex = hex
                                try check(.primary, hex)
                            }
                        } else {
                            try check(.primary, accent.rawValue)
                        }
                    }
                    for style in ChartStyle.allCases {
                        StrandPalette.chartStyle = style
                        try check(.destructive, style.rawValue)
                    }
                }
            }
            try XCTUnwrap(result).get()
        }
        XCTAssertEqual(mint.count, 2)
        if mint.count == 2 { XCTAssertGreaterThan(mint[1], mint[0]) }
    }
}
#endif
