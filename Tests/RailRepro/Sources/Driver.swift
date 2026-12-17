import XCTest

/// Runs commands dropped into RAILREPRO_DIR as `cmd-<n>.json` (a list of
/// steps) and answers each in `out-<n>.json`, until told to stop. One launch
/// then serves a whole investigation, in any app, without rebuilding.
final class Driver: XCTestCase {
    func testDrive() throws {
        continueAfterFailure = true
        let dir = URL(fileURLWithPath: try XCTUnwrap(ProcessInfo.processInfo.environment["RAILREPRO_DIR"]))
        var n = 0
        try "up".write(to: dir.appendingPathComponent("ready"), atomically: true, encoding: .utf8)
        var idleSince = Date()
        while Date().timeIntervalSince(idleSince) < 3600 {
            let cmd = dir.appendingPathComponent("cmd-\(n).json")
            guard let data = try? Data(contentsOf: cmd),
                  let steps = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                Thread.sleep(forTimeInterval: 0.05)
                continue
            }
            var answers: [Any] = []
            var stop = false
            for step in steps {
                if step["do"] as? String == "stop" { stop = true; break }
                answers.append(run(step, dir: dir))
            }
            let out = try JSONSerialization.data(withJSONObject: answers, options: .prettyPrinted)
            try out.write(to: dir.appendingPathComponent("out-\(n).json"), options: .atomic)
            if stop { return }
            n += 1
            idleSince = Date()
        }
    }

    private func app(_ step: [String: Any]) -> XCUIApplication {
        XCUIApplication(bundleIdentifier: step["app"] as? String ?? "com.apple.springboard")
    }

    private func element(_ step: [String: Any]) -> XCUIElement {
        let type = XCUIElement.ElementType(rawValue: UInt(step["type"] as? Int ?? 0)) ?? .any
        let query = app(step).descendants(matching: type)
        if let label = step["label"] as? String {
            return query.matching(NSPredicate(format: "label == %@ OR identifier == %@ OR placeholderValue == %@", label, label, label)).element(boundBy: step["index"] as? Int ?? 0)
        }
        return query.element(boundBy: step["index"] as? Int ?? 0)
    }

    private func run(_ step: [String: Any], dir: URL) -> Any {
        switch step["do"] as? String {
        case "launch":
            let a = app(step)
            a.launchArguments = step["args"] as? [String] ?? []
            a.launch(); return "launched"
        case "activate":
            app(step).activate(); return "activated"
        case "terminate":
            app(step).terminate(); return "terminated"
        case "home":
            XCUIDevice.shared.press(.home); return "home"
        case "rotate":
            XCUIDevice.shared.orientation = UIDeviceOrientation(rawValue: step["to"] as? Int ?? 1) ?? .portrait
            return XCUIDevice.shared.orientation.rawValue
        case "hinge":
            return Synth.setHingeDegrees(step["deg"] as? Double ?? 180)
        case "orientation":
            return XCUIDevice.shared.orientation.rawValue
        case "sleep":
            Thread.sleep(forTimeInterval: step["s"] as? Double ?? 0.5); return "slept"
        case "tree":
            return app(step).debugDescription
        case "tap":
            let e = element(step)
            guard e.waitForExistence(timeout: 5) else { return "missing" }
            e.tap(); return "tapped"
        case "frame":
            let e = element(step)
            guard e.exists else { return "missing" }
            return [e.frame.minX, e.frame.minY, e.frame.width, e.frame.height]
        case "value":
            return element(step).value as? String ?? "nil"
        case "shot":
            guard let image = Synth.image(ofScreen: step["screen"] as? Int ?? 0) else { return "no such screen" }
            try? image.pngData()?.write(to: dir.appendingPathComponent(step["name"] as? String ?? "shot.png"))
            return [image.size.width, image.size.height]
        case "screens":
            return Synth.screens()
        case "stroke":
            // Points in the interface's own coordinates, as XCUITest frames.
            let fingers = step["fingers"] as? [[[NSNumber]]] ?? []
            return Synth.play(fingers, orientation: step["o"] as? Int ?? 1, display: step["display"])
        default:
            return "unknown"
        }
    }
}
