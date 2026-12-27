// PhysioNet MIT annotation format, https://physionet.org/physiotools/wag/annot-5.htm
// Reads only checked local reference beat labels. Does no signal detection.
import Foundation

struct Annotation { let tick: Int; let normal: Bool }

func annotations(_ bytes: [UInt8]) -> [Annotation] {
    var i = 0, t = 0
    func next() -> Int {
        precondition(i + 1 < bytes.count)
        defer { i += 2 }
        return Int(bytes[i]) + 256 * Int(bytes[i + 1])
    }
    var out: [Annotation] = []
    while i + 1 < bytes.count {
        let n = next()
        if n == 0 { return out }
        let tag = n >> 10, value = n & 1023
        switch tag {
        case 59:
            let hi = next(), lo = next()
            t += Int(Int32(bitPattern: UInt32(hi << 16 | lo)))
        case 60...62: break
        case 63: i += value + (value & 1)
        default:
            t += value
            // Conservatively veto an entire window for any annotation
            // other than NORMAL, even if it is just a rhythm change.
            out.append(Annotation(tick: t, normal: tag == 1))
        }
        // The initial WFDB resolution marker can SKIP to -1, then reset to
        // tick zero. A real annotation must still carry nonnegative time.
        precondition(i <= bytes.count && (t >= 0 || tag == 59))
    }
    preconditionFailure("Missing annotation terminator")
}
