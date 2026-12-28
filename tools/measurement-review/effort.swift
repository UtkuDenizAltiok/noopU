// From app/, after building night-lab:
// bash dist/tools/measurement-review/compile.sh effort /tmp/effort-readout Strand/Data/Units.swift
import Foundation

@main
struct EffortReadoutCheck {
    static func main() {
        var differences = 0
        var sum = 0
        for i in 0...10_000 {
            let tenth = (21 * i + 500) / 1_000
            let text = UnitFormatter.effortDisplay(Double(i) / 100, scale: .whoop)
            let want = "\(tenth / 10).\(tenth % 10)"
            if text != want {
                differences += 1
                print("hundredths", i, "got", text, "expected", want)
            }
            sum += Int((Double(text)! * 10).rounded())
        }
        print(10_001, "values", differences, "differences, sum", sum)
        if differences > 0 { exit(1) }
    }
}
