import Foundation

/// Minimal dependency-free assertion harness (XCTest is unavailable under
/// Command Line Tools). Accumulates failures and prints a summary.
final class Check {
    private(set) var passed = 0
    private(set) var failures: [String] = []
    private var currentGroup = ""

    func group(_ name: String) { currentGroup = name }

    func equal<T: Equatable>(_ a: T, _ b: T,
                             _ file: StaticString = #fileID, _ line: UInt = #line) {
        record(a == b, "expected \(b), got \(a)", file, line)
    }

    func isTrue(_ cond: Bool, _ msg: @autoclosure () -> String = "expected true",
                _ file: StaticString = #fileID, _ line: UInt = #line) {
        record(cond, msg(), file, line)
    }

    func throwsError<E: Error & Equatable>(_ expected: E, _ body: () throws -> Void,
                                           _ file: StaticString = #fileID, _ line: UInt = #line) {
        do {
            try body()
            record(false, "expected throw \(expected), got none", file, line)
        } catch let e as E {
            equal(e, expected, file, line)
        } catch {
            record(false, "expected \(expected), got \(error)", file, line)
        }
    }

    private func record(_ ok: Bool, _ msg: @autoclosure () -> String,
                        _ file: StaticString, _ line: UInt) {
        if ok {
            passed += 1
        } else {
            failures.append("✘ [\(currentGroup)] \(msg()) (\(file):\(line))")
        }
    }

    /// Print summary; returns true if everything passed.
    func report() -> Bool {
        if failures.isEmpty {
            print("✓ all \(passed) checks passed")
            return true
        }
        print("\(failures.count) failure(s), \(passed) passed:")
        for f in failures { print("  \(f)") }
        return false
    }
}
