import Foundation

// Collects test results and, when JUNIT_XML names a file, writes them there as
// a JUnit XML report. The Specify gate reads that report for `Verify: test`
// links. Shared by the gesture and dictation drivers.

enum JUnit {
    private static var cases: [(name: String, failure: String?)] = []

    static func record(_ name: String, failure: String? = nil) {
        cases.append((name, failure))
    }

    static func write(suite: String) {
        guard let path = ProcessInfo.processInfo.environment["JUNIT_XML"], !path.isEmpty else { return }
        let failures = cases.filter { $0.failure != nil }.count
        var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xml += "<testsuites>\n"
        xml += "  <testsuite name=\"\(escape(suite))\" tests=\"\(cases.count)\" failures=\"\(failures)\">\n"
        for entry in cases {
            let open = "    <testcase classname=\"\(escape(suite))\" name=\"\(escape(entry.name))\""
            if let failure = entry.failure {
                xml += "\(open)>\n      <failure message=\"\(escape(failure))\"/>\n    </testcase>\n"
            } else {
                xml += "\(open)/>\n"
            }
        }
        xml += "  </testsuite>\n</testsuites>\n"
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            try xml.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            print("could not write \(path): \(error)")
            exit(2)
        }
    }

    private static func escape(_ text: String) -> String {
        var out = ""
        for char in text {
            switch char {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&apos;"
            default: out.append(char)
            }
        }
        return out
    }
}
