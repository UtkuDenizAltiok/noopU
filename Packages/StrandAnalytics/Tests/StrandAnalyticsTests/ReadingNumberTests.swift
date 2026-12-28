import XCTest
@testable import StrandAnalytics

final class ReadingNumberTests: XCTestCase {
    /// The expected output uses integer hundredths, with both neighbors of every halfway value.
    func testExactGridAndAdjacentRepresentableValues() {
        let (count, digest) = readingDigest()
        XCTAssertEqual(count, 66_574)
        XCTAssertEqual(digest, 0xb0917b9cdfb2f6fb)
    }

    func testFixedAndLocalizedOutputUseTheSameReading() {
        XCTAssertEqual(ReadingNumber.oneDecimal(0.45.nextDown), "0.4")
        XCTAssertEqual(ReadingNumber.oneDecimal(0.45), "0.5")
        XCTAssertEqual(ReadingNumber.oneDecimal(0.45.nextUp), "0.5")
        XCTAssertEqual(ReadingNumber.oneDecimal(15.05), "15.1")
        XCTAssertEqual(ReadingNumber.oneDecimal(15.05, locale: Locale(identifier: "de_DE")), "15,1")
        XCTAssertEqual(ReadingNumber.oneDecimal(-0.04, signed: true), "+0.0")
        XCTAssertEqual(ReadingNumber.oneDecimal(-0.04), "0.0")
        XCTAssertNil(ReadingNumber.tenths(.infinity))
        XCTAssertNil(ReadingNumber.tenths(.nan))
        XCTAssertNil(ReadingNumber.tenths(-.greatestFiniteMagnitude))
        XCTAssertEqual(RecoveryScorer.displayRounded(0.45.nextDown, fractionDigits: 1), 0.4)
        XCTAssertEqual(RecoveryScorer.displayRounded(-0.45, fractionDigits: 1), -0.5)
    }
}

private func readingDigest() -> (Int, UInt64) {
    var hash = UInt64(0), count = 0
    func feed(_ value: Double) {
        for signed in [false, true] {
            let text = ReadingNumber.oneDecimal(value, signed: signed)
            for byte in text.utf8 { hash = hash &* 31 &+ UInt64(byte) }
            hash = hash &* 31 &+ 10
            count += 1
        }
    }
    for i in -12_800...12_800 { feed(Double(i) / 100) }
    for i in 0..<1_280 {
        let middle = Double(2 * i + 1) / 20
        for value in [middle.nextDown, middle, middle.nextUp] {
            feed(value)
            feed(-value)
        }
    }
    for v in [Double.nan, .infinity, -.infinity, .greatestFiniteMagnitude, -.greatestFiniteMagnitude, -0.0] { feed(v) }
    return (count, hash)
}
