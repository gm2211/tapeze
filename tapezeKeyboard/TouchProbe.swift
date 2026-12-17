#if DEBUG
import UIKit

/// Debug builds only: writes every touch sample the keyboard is handed, the
/// geometry it was read in and what it did, as JSON lines in the app group
/// (`touchprobe.jsonl`), so an injected stroke can be compared with the one
/// the keyboard heard. Used by Tests/RailRepro. Nothing here is compiled into
/// a release build.
enum TouchProbe {
    private static let queue = DispatchQueue(label: "touchprobe")
    private static let handle: FileHandle? = {
        guard let dir = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: KeyboardState.appGroupSuiteName
        ) else { return nil }
        let url = dir.appendingPathComponent("touchprobe.jsonl")
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        let handle = try? FileHandle(forWritingTo: url)
        _ = try? handle?.seekToEnd()
        return handle
    }()

    static func log(_ event: String, _ fields: [String: Any] = [:]) {
        var line = fields
        line["e"] = event
        line["t"] = ProcessInfo.processInfo.systemUptime
        line["pid"] = Int(ProcessInfo.processInfo.processIdentifier)
        guard let data = try? JSONSerialization.data(withJSONObject: line, options: .sortedKeys) else { return }
        queue.async { handle?.write(data + Data([10])) }
    }

    private static var last: [String: String] = [:]

    /// Logs a reading only when it differs from the last one.
    static func logIfChanged(_ event: String, _ fields: [String: Any]) {
        let text = fields.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        guard last[event] != text else { return }
        last[event] = text
        log(event, fields)
    }

    static func point(_ p: CGPoint) -> [Double] { [round2(p.x), round2(p.y)] }
    static func rect(_ r: CGRect?) -> [Double] {
        guard let r else { return [] }
        return [round2(r.minX), round2(r.minY), round2(r.width), round2(r.height)]
    }
    private static func round2(_ v: CGFloat) -> Double {
        v.isFinite ? (Double(v) * 100).rounded() / 100 : -99999
    }

    /// One touch, exactly as UIKit delivered it, before any of our code.
    static func touch(_ touch: UITouch, phase: String, event: UIEvent?, view: UIView) {
        let window = view.window
        var f: [String: Any] = [
            "id": "\(UInt(bitPattern: ObjectIdentifier(touch).hashValue) % 1_000_000)",
            "phase": phase,
            "type": touch.type.rawValue,
            "ts": touch.timestamp,
            "local": point(touch.location(in: view)),
            "precise": point(touch.preciseLocation(in: view)),
            "win": point(touch.location(in: nil)),
            "radius": Double(touch.majorRadius),
            "radiusTol": Double(touch.majorRadiusTolerance),
            "coalesced": (event?.coalescedTouches(for: touch) ?? []).map { point($0.location(in: view)) },
            "down": event?.allTouches?.count ?? -1,
        ]
        if phase == "began", let window {
            f["viewInWindow"] = rect(view.convert(view.bounds, to: nil))
            f["window"] = rect(window.bounds)
            f["windowOnScreen"] = rect(window.convert(window.bounds, to: window.screen.coordinateSpace))
            f["screen"] = rect(window.screen.bounds)
            f["touchOnScreen"] = point(window.convert(touch.location(in: nil), to: window.screen.coordinateSpace))
            f["windowClass"] = String(describing: type(of: window))
            f["recognizers"] = (touch.gestureRecognizers ?? []).map {
                "\(type(of: $0)) delaysBegan=\($0.delaysTouchesBegan) view=\($0.view.map { String(describing: type(of: $0)) } ?? "-")"
            }
        }
        log("touch", f)
    }

    private static var gapTimer: Timer?
    private static var lastTick: TimeInterval = 0

    /// Logs whenever the main thread was busy for over 30ms.
    static func watchMainThread() {
        guard gapTimer == nil else { return }
        lastTick = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 0.005, repeats: true) { _ in
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastTick > 0.030 { log("gap", ["ms": ((now - lastTick) * 1000).rounded()]) }
            lastTick = now
        }
        RunLoop.main.add(timer, forMode: .common)
        gapTimer = timer
    }
}
#endif
