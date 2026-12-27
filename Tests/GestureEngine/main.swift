import CoreGraphics
import Foundation

// Gesture-engine regression tests. Run with scripts/test-gestures.sh.
//
// The grid mirrors the default letter layer: 3x3 keys of 78x72pt. Swipe
// labels and hidden symbol targets come from the real layout tables, wired up
// the same way KeyboardView does while the symbol labels are hidden.

let keyWidth: CGFloat = 78
let keyHeight: CGFloat = 72
let halfSide = min(keyWidth, keyHeight) / 2
let hiddenSymbolGate: CGFloat = 0.80 // KeyboardView.symbolSwipeMinimumReach, overlay hidden

func makeEngine() -> GestureEngine {
    let engine = GestureEngine()
    var regions: [GridPosition: CGRect] = [:]
    for row in 0..<3 {
        for col in 0..<3 {
            regions[GridPosition(row: row, col: col)] = CGRect(
                x: CGFloat(col) * keyWidth, y: CGFloat(row) * keyHeight,
                width: keyWidth, height: keyHeight
            )
        }
    }
    engine.updateKeyRegions(regions)
    let letters = KeyboardLayoutData.letterGrid
    let overlay = KeyboardLayoutData.symbolOverlayGrid
    engine.labeledDirections = { pos in
        var directions = Set(letters[pos.row][pos.col].swipes.keys)
        if pos == GridPosition(row: 2, col: 0) { directions.insert(.bottomRight) } // tab
        return directions
    }
    engine.hiddenTargetDirections = { pos in
        Set(overlay[pos.row][pos.col].swipes.keys).subtracting(engine.labeledDirections(pos))
    }
    engine.hiddenTargetMinimumReach = { hiddenSymbolGate }
    return engine
}

/// What the keyboard types for a gesture result on the letter layer with the
/// symbol labels hidden (mirrors KeyboardView.handleSwipe).
func typed(_ result: GestureResult) -> String {
    let letters = KeyboardLayoutData.letterGrid
    let overlay = KeyboardLayoutData.symbolOverlayGrid
    switch result {
    case .tap(let pos):
        return letters[pos.row][pos.col].tap
    case .swipe(let pos, let direction, let reach):
        let key = letters[pos.row][pos.col]
        if let char = key.swipes[direction] { return char }
        if reach >= hiddenSymbolGate, let char = overlay[pos.row][pos.col].swipes[direction] { return char }
        return key.tap
    case .swipeBack(let pos, _, _), .circle(let pos):
        return letters[pos.row][pos.col].tap.uppercased()
    default:
        return "<none>"
    }
}

/// A straight stroke on `key`, touching down at `offset` from the key centre
/// and travelling `length` points at `degrees` (0 = right, counter-clockwise,
/// screen y down), sampled every 4pt like a fast flick.
func stroke(
    on key: GridPosition, degrees: Double, length: CGFloat,
    offset: CGPoint = .zero, engine: GestureEngine = makeEngine()
) -> GestureResult {
    let centre = CGPoint(
        x: CGFloat(key.col) * keyWidth + keyWidth / 2 + offset.x,
        y: CGFloat(key.row) * keyHeight + keyHeight / 2 + offset.y
    )
    let radians = degrees * .pi / 180
    let ux = CGFloat(cos(radians)), uy = CGFloat(-sin(radians))
    engine.touchBegan(at: centre)
    var travelled: CGFloat = 4
    while travelled < length {
        engine.touchMoved(to: CGPoint(x: centre.x + ux * travelled, y: centre.y + uy * travelled))
        travelled += 4
    }
    return engine.touchEnded(at: CGPoint(x: centre.x + ux * length, y: centre.y + uy * length))
}

var failures = 0
var passes = 0

func expect(_ name: String, _ actual: String, _ expected: String) {
    if actual == expected {
        passes += 1
        JUnit.record(name)
        print("  ok   \(name)")
    } else {
        failures += 1
        JUnit.record(name, failure: "typed \"\(actual)\", expected \"\(expected)\"")
        print("  FAIL \(name): typed \"\(actual)\", expected \"\(expected)\"")
    }
}

let iKey = GridPosition(row: 0, col: 2)
let tKey = GridPosition(row: 2, col: 0)
let eKey = GridPosition(row: 2, col: 1)
let committed = halfSide * 1.0 // a flick to the key edge

print("\"?\" vs \"x\" on the i key")
// Leftward flicks that dip below horizontal, the way a right thumb arcs.
for dip in [0.0, 5, 10, 15, 20] {
    expect("left flick dipping \(Int(dip))° types ?", typed(stroke(on: iKey, degrees: 180 + dip, length: committed)), "?")
}
expect("left flick touching down low on the key types ?",
       typed(stroke(on: iKey, degrees: 188, length: committed, offset: CGPoint(x: 8, y: 14))), "?")
expect("short left flick (under the symbol gate) still types x, not ?",
       typed(stroke(on: iKey, degrees: 195, length: halfSide * 0.65)), "x")
// "x" itself must stay easy to hit.
for angle in [205.0, 225, 245] {
    expect("down-left flick at \(Int(angle))° types x", typed(stroke(on: iKey, degrees: angle, length: committed)), "x")
}
expect("plain tap types i", typed(stroke(on: iKey, degrees: 180, length: 4)), "i")

print("labeled letters keep their wider sector next to empty directions")
// "e": left is empty, bottom-left is "," — a crooked "," still lands.
expect("e flick at 200° types ,", typed(stroke(on: eKey, degrees: 200, length: committed)), ",")
// "t": short crooked "y" stroke near the hidden top symbol still types y.
expect("short t flick at 72° types y", typed(stroke(on: tKey, degrees: 72, length: halfSide * 0.65)), "y")
expect("t flick at 45° types y", typed(stroke(on: tKey, degrees: 45, length: committed)), "y")

print("taps that drift stay taps")
let oKey = GridPosition(row: 1, col: 1)
// A thumb rolling off a fast tap moves the contact point 15-20pt. On the key
// that types the centre letter, wherever the drift heads.
for angle in [0.0, 45, 90, 135, 180, 225, 270, 315] {
    expect("o tap drifting 20pt at \(Int(angle))° types o", typed(stroke(on: oKey, degrees: angle, length: 20)), "o")
}
// The same drift from near the key edge crosses into the neighbour. That is
// still a tap, not a swipe toward the neighbour ("b" for "o").
expect("o tap near right edge drifting 17pt into r types o",
       typed(stroke(on: oKey, degrees: 0, length: 17, offset: CGPoint(x: keyWidth / 2 - 5, y: 0))), "o")
expect("o tap near top edge drifting 17pt into n types o",
       typed(stroke(on: oKey, degrees: 90, length: 17, offset: CGPoint(x: 0, y: -(keyHeight / 2 - 5)))), "o")
expect("e tap near left edge drifting 17pt into t types e",
       typed(stroke(on: eKey, degrees: 180, length: 17, offset: CGPoint(x: -(keyWidth / 2 - 5), y: 0))), "e")
// Deliberate swipes still land, including short ones and ones that cross.
expect("short o flick right (0.65 half-sides) types b", typed(stroke(on: oKey, degrees: 0, length: halfSide * 0.65)), "b")
expect("o swipe right into r types b", typed(stroke(on: oKey, degrees: 0, length: keyWidth * 0.8)), "b")
expect("o swipe up-left types q", typed(stroke(on: oKey, degrees: 135, length: committed)), "q")

print("split keyboard on wide screens")
// Default 294pt keyboard: 78pt keys with 2pt gaps (a 238pt grid), a 2pt gap,
// and a one-key 78pt rail, so one half is 318pt wide.
func sizing(_ mode: SplitKeyboardMode, width: CGFloat) -> SplitSizing {
    SplitSizing.resolve(mode: mode, totalWidth: width, fullKeyWidth: keyWidth, fullRailWidth: 78, spacing: 2)
}
func split(
    width: CGFloat, railOnRight: Bool = true, rightRailOnRight: Bool = false,
    mode splitMode: SplitKeyboardMode = .wideScreens, offsets: SplitHalfOffsets = .zero
) -> SplitMirrorLayout? {
    let size = sizing(splitMode, width: width)
    return SplitMirrorLayout.make(
        enabled: size.isSplit, totalWidth: width, keyWidth: size.keyWidth, spacing: 2,
        mainGridWidth: size.keyWidth * 3 + 4, railWidth: size.railWidth,
        primaryRailOnRight: railOnRight, mirrorRailOnRight: rightRailOnRight, offsets: offsets
    )
}
func mode(_ layout: SplitMirrorLayout?) -> String { layout == nil ? "single" : "split" }
expect("iPhone portrait (393pt) stays single", mode(split(width: 393)), "single")
expect("narrow landscape (700pt) stays single", mode(split(width: 700)), "single")
expect("iPad / unfolded (1000pt) splits", mode(split(width: 1000)), "split")
expect("setting off keeps one keyboard", mode(split(width: 1000, mode: .off)), "single")
expect("Always splits iPhone portrait (393pt)", mode(split(width: 393, mode: .always)), "split")
expect("Always splits unfolded portrait (700pt)", mode(split(width: 700, mode: .always)), "split")
let squeezed = sizing(.always, width: 393)
// (393 - 12 - 12) / 8 = 46.125pt keys, rail one key wide.
expect("Always narrows keys to fit two halves", "\(squeezed.keyWidth),\(squeezed.railWidth)", "46.125,46.125")
expect("Always keeps full keys where they fit", "\(sizing(.always, width: 1000).keyWidth)", "78.0")
if let mirror = split(width: 393, mode: .always) {
    // Halves are 4 x 46.125 + 6 = 190.5pt. Left (primary): grid from 0.
    // Right (mirror): rail 202.5...248.625, grid from 250.625.
    expect("squeezed halves leave a 12pt middle gap", "\(393 - 2 * (mirror.maxX - mirror.minX))", "12.0")
    expect("squeezed primary grid starts at the left edge", "\(mirror.primaryGridX)", "0.0")
    expect("squeezed mirror grid touch maps onto the primary grid", "\(300 + mirror.offset(forX: 300))", "\(300 - 250.625)")
}
if let mirror = split(width: 1000) {
    // Rails on the inner side, grids out to the edges.
    // Primary (left): grid 0...238, rail 240...318. Mirror (right): rail 682...760, grid 762...1000.
    expect("primary grid runs to the left edge", "\(mirror.primaryGridX)", "0.0")
    expect("mirror rail sits on the inner side, grid at the right edge", "\(mirror.railX),\(mirror.gridX),\(mirror.railOnRight)", "682.0,762.0,false")
    expect("mirror grid touch maps onto the primary grid", "\(800 + mirror.offset(forX: 800))", "38.0")
    expect("mirror rail touch maps onto the primary rail", "\(700 + mirror.offset(forX: 700))", "258.0")
    expect("primary touches are not shifted", "\(mirror.offset(forX: 100))", "0.0")
    expect("the gap between halves is not shifted", "\(mirror.offset(forX: 450))", "0.0")
    // Halves end at 318 and start at 682; the column keeps a 2pt gap each side.
    expect("gap runs between the halves", "\(mirror.gapMinX),\(mirror.gapMaxX)", "318.0,682.0")
    // 360pt free: "widen" fills it; two columns cap at 186pt, centred.
    expect("widened tool column fills the gap", "\(mirror.toolColumn(height: 294, mode: .widen)?.frame ?? .zero)", "\(CGRect(x: 320, y: 0, width: 360, height: 294))")
    expect("two-column tool column sits centred in the gap", "\(mirror.toolColumn(height: 294, mode: .twoColumns).map { "\($0.columns) \($0.frame)" } ?? "")", "2 \(CGRect(x: 407, y: 0, width: 186, height: 294))")
}
if let mirror = split(width: 393, mode: .always) {
    expect("a 12pt squeezed gap gets no tool column", "\(mirror.toolColumn(height: 294, mode: .widen) == nil)", "true")
}
if let mirror = split(width: 1000, railOnRight: false, rightRailOnRight: false) {
    // Both rails left. Primary (left): rail 0...78, grid 80...318. Mirror (right): rail 682...760, grid 762...1000.
    expect("both rails left: the left half is still the primary", "\(mirror.primaryGridX)", "80.0")
    expect("both rails left: mirror rail on its left", "\(mirror.railX),\(mirror.railOnRight)", "682.0,false")
    expect("both rails left: grid touch maps onto the primary grid", "\(800 + mirror.offset(forX: 800))", "118.0")
    expect("both rails left: rail touch maps onto the primary rail", "\(700 + mirror.offset(forX: 700))", "18.0")
    expect("both rails left: gap still runs between the halves", "\(mirror.gapMinX),\(mirror.gapMaxX)", "318.0,682.0")
}
if let mirror = split(width: 1000, railOnRight: true, rightRailOnRight: true) {
    // The default: both rails right. Primary: grid 0...238, rail 240...318. Mirror: grid 682...920, rail 922...1000.
    expect("both rails right: mirror rail on the outer right edge", "\(mirror.railX),\(mirror.gridX),\(mirror.railOnRight)", "922.0,682.0,true")
    expect("both rails right: grid touch maps onto the primary grid", "\(700 + mirror.offset(forX: 700))", "18.0")
    expect("both rails right: rail touch maps onto the primary rail", "\(950 + mirror.offset(forX: 950))", "268.0")
}

print("dragging the split halves")
if let moved = split(width: 1000, offsets: SplitHalfOffsets(left: 100, right: 50)) {
    expect("moved halves sit in from the edges", "\(moved.leftHalf),\(moved.rightHalf)", "100.0...418.0,632.0...950.0")
    expect("the primary grid moves with its half", "\(moved.primaryGridX)", "100.0")
    expect("the mirror still maps onto the primary", "\(800 + moved.offset(forX: 800))", "188.0")
    expect("the gap narrows", "\(moved.gapMinX),\(moved.gapMaxX)", "418.0,632.0")
    expect("a finger on the left half", "\(moved.isLeftHalf(atX: 200).map { "\($0)" } ?? "nil")", "true")
    expect("a finger on the right half", "\(moved.isLeftHalf(atX: 700).map { "\($0)" } ?? "nil")", "false")
    expect("a finger between the halves", "\(moved.isLeftHalf(atX: 500).map { "\($0)" } ?? "nil")", "nil")
    expect("a finger outside the halves", "\(moved.isLeftHalf(atX: 980).map { "\($0)" } ?? "nil")", "nil")
}
if let home = split(width: 1000) {
    let start = home.offsets
    // 364pt free, 12pt kept between: 352pt of travel in all.
    expect("drag the left half in 100pt", "\(home.dragging(left: true, from: start, by: 100))", "\(SplitHalfOffsets(left: 100, right: 0))")
    expect("drag the right half in 80pt", "\(home.dragging(left: false, from: start, by: -80))", "\(SplitHalfOffsets(left: 0, right: 80))")
    expect("a half stops short of the other", "\(home.dragging(left: true, from: start, by: 1000))", "\(SplitHalfOffsets(left: 352, right: 0))")
    expect("a half stops at the outer edge", "\(home.dragging(left: true, from: start, by: -50))", "\(SplitHalfOffsets(left: 0, right: 0))")
}
if let nearly = split(width: 1000, offsets: SplitHalfOffsets(left: 300, right: 0)) {
    expect("the other half stops at the moved one", "\(nearly.dragging(left: false, from: nearly.offsets, by: -200))", "\(SplitHalfOffsets(left: 300, right: 52))")
}
expect("saved offsets wider than this screen are pulled back in",
       "\(split(width: 1000, offsets: SplitHalfOffsets(left: 400, right: 400))!.offsets)",
       "\(SplitHalfOffsets(left: 176, right: 176))")
expect("squeezed halves can't move", "\(split(width: 393, mode: .always, offsets: SplitHalfOffsets(left: 40, right: 0))!.offsets)", "\(SplitHalfOffsets(left: 0, right: 0))")
if let wide = SplitMirrorLayout.make(
    enabled: true, totalWidth: 1000, keyWidth: 78, spacing: 2, mainGridWidth: 238, railWidth: 78,
    primaryRailOnRight: true, mirrorRailOnRight: true, bleed: SplitHalfOffsets(left: 60, right: 60)
) {
    // 60pt of window beyond each side of the input view.
    expect("with bleed, the left half drags out to the screen edge", "\(wide.dragging(left: true, from: .zero, by: -100))", "\(SplitHalfOffsets(left: -60, right: 0))")
    expect("with bleed, the right half drags out to the screen edge", "\(wide.dragging(left: false, from: .zero, by: 100))", "\(SplitHalfOffsets(left: 0, right: -60))")
    expect("with bleed, inward travel is unchanged", "\(wide.dragging(left: true, from: .zero, by: 1000))", "\(SplitHalfOffsets(left: 352, right: 0))")
    let out = SplitMirrorLayout.make(
        enabled: true, totalWidth: 1000, keyWidth: 78, spacing: 2, mainGridWidth: 238, railWidth: 78,
        primaryRailOnRight: true, mirrorRailOnRight: true,
        offsets: SplitHalfOffsets(left: -200, right: -30), bleed: SplitHalfOffsets(left: 60, right: 60)
    )!
    expect("saved offsets past the bleed stop at the screen edge", "\(out.offsets)", "\(SplitHalfOffsets(left: -60, right: -30))")
    expect("a half in the bleed starts left of the input view", "\(out.leftHalf)", "-60.0...258.0")
    expect("a touch in the bleed is on that half", "\(out.isLeftHalf(atX: -20).map { "\($0)" } ?? "nil")", "true")
}
expect("without bleed, saved outward offsets stay at the edge",
       "\(split(width: 1000, offsets: SplitHalfOffsets(left: -50, right: 0))!.offsets)", "\(SplitHalfOffsets(left: 0, right: 0))")

print("split halves reach into the tray beside the input view")
let reach = TrayReach.make(bleed: SplitHalfOffsets(left: 68, right: 68.5))
expect("reach leaves an 8pt tray rim", "\(reach)", "\(TrayReach(left: 60, right: 60))")
expect("no strips, no reach", "\(TrayReach.make(bleed: .zero))", "\(TrayReach.zero)")
expect("what's left of the strip can still be dragged into", "\(reach.remaining(of: SplitHalfOffsets(left: 68, right: 68)))", "\(SplitHalfOffsets(left: 8, right: 8))")
let base = SplitSizing(isSplit: true, keyWidth: 65, railWidth: 65)
// 120pt of reach: each half gets 60pt over 3 keys and the rail, 15pt each.
expect("keys and rail widen into the reach", "\(TrayReach.grow(base, reach: 120, keyHeight: 64))", "\(SplitSizing(isSplit: true, keyWidth: 80, railWidth: 80))")
// 1.3 x 56 = 72.8: keys stop there, the rest widens the gap.
expect("keys stop at 1.3:1", String(format: "%.1f", TrayReach.grow(base, reach: 120, keyHeight: 56).keyWidth), "72.8")
expect("a single keyboard doesn't grow", "\(TrayReach.grow(SplitSizing(isSplit: false, keyWidth: 65, railWidth: 65), reach: 120, keyHeight: 64))", "\(SplitSizing(isSplit: false, keyWidth: 65, railWidth: 65))")

print("resizing the split keys with a half's corner handle")
// Duo landscape, 723pt: two halves of 74pt keys and rails leave 1.5 keys.
expect("widest key that keeps a Duo split", String(format: "%.0f", SplitSizing.widestFullKeyWidth(totalWidth: 723, spacing: 2, minimumRail: 60)), "74")
expect("narrow screens keep the rail at its minimum", String(format: "%.0f", SplitSizing.widestFullKeyWidth(totalWidth: 500, spacing: 2, minimumRail: 60)), "49")
expect("key rows split a 240pt keyboard in four", String(format: "%.1f", KeyRows.keyHeight(totalHeight: 240, spacing: 2)), "58.5")
expect("a short keyboard keeps a 56pt space bar", String(format: "%.1f", KeyRows.keyHeight(totalHeight: 200, spacing: 2)), "46.0")
let resize = SplitResize(
    isLeft: true, startKeyWidth: 56, startHeight: 240, startLayoutHeight: 240,
    heightRange: 200...400, widestKeyWidth: 74, minimumRail: 60, spacing: 2
)
let tallNarrow = resize.result(dx: -24, dy: -60)
// 60pt up: 300pt tall, 73.5pt rows. 24pt outward over three columns: 48pt keys.
expect("up makes the keyboard taller", String(format: "%.0f", tallNarrow.height), "300")
expect("outward narrows the keys", String(format: "%.1f", tallNarrow.keyWidth), "48.0")
expect("the shape is saved as width:height", String(format: "%.3f", tallNarrow.aspect), "0.653")
expect("keys never get wider than keeps the split", String(format: "%.1f", resize.result(dx: 200, dy: 0).keyWidth), "74.0")
expect("keys never get narrower than 0.6:1", String(format: "%.2f", resize.result(dx: -200, dy: 0).aspect), "0.60")
expect("down stops at the shortest keyboard", String(format: "%.0f", resize.result(dx: 0, dy: 100).height), "200")
let rightResize = SplitResize(
    isLeft: false, startKeyWidth: 56, startHeight: 240, startLayoutHeight: 240,
    heightRange: 200...400, widestKeyWidth: 74, minimumRail: 60, spacing: 2
)
expect("on the right half, left is inward", String(format: "%.1f", rightResize.result(dx: -30, dy: 0).keyWidth), "66.0")
expect("saved shapes stay in range", String(format: "%.1f", SplitSizing.clampedAspect(3)), "1.6")

print("globe out-and-back toggles the split")
func globeStroke(_ path: [CGPoint]) -> String {
    let engine = makeEngine()
    let globe = CGRect(x: keyWidth - 20, y: keyHeight - 20, width: 40, height: 40)
    engine.updateGlobeRegion(globe)
    let origin = CGPoint(x: globe.midX, y: globe.midY)
    engine.touchBegan(at: origin)
    for p in path.dropLast() { engine.touchMoved(to: CGPoint(x: origin.x + p.x, y: origin.y + p.y)) }
    let last = path.last ?? .zero
    if case .specialSwipe(let special) = engine.touchEnded(at: CGPoint(x: origin.x + last.x, y: origin.y + last.y)) {
        return "\(special)"
    }
    return "<none>"
}
let outAndBackLeft = (1...12).map { CGPoint(x: -CGFloat($0) * 4, y: 0) } + (0...11).reversed().map { CGPoint(x: -CGFloat($0) * 4, y: 0) }
expect("globe swipe left and back right toggles split", globeStroke(outAndBackLeft), "globeBackAndForth")
let outAndBackRight = (1...12).map { CGPoint(x: CGFloat($0) * 4, y: 0) } + (0...11).reversed().map { CGPoint(x: CGFloat($0) * 4, y: 0) }
expect("globe swipe right and back left toggles split", globeStroke(outAndBackRight), "globeBackAndForth")
expect("straight globe swipe left is not the split toggle", globeStroke((1...12).map { CGPoint(x: -CGFloat($0) * 4, y: 0) }), "globeSwipeLeft")

print("a circle on the globe flips the keyboard either way round")
// Thumb circles rarely close: they overshoot past a full turn, lift short of
// one, come out as ovals and drift. Each is drawn both ways round from eight
// starting points.
func globeRing(clockwise: Bool, startAngle: Double, turns: Double, rx: CGFloat, ry: CGFloat, drift: CGPoint = .zero) -> [CGPoint] {
    let n = Int(36 * turns)
    return (1...n).map { i in
        let a = startAngle + (clockwise ? 1 : -1) * 2 * .pi * Double(i) / 36
        let f = CGFloat(i) / CGFloat(n)
        return CGPoint(
            x: rx * CGFloat(cos(a)) - rx * CGFloat(cos(startAngle)) + drift.x * f,
            y: ry * CGFloat(sin(a)) - ry * CGFloat(sin(startAngle)) + drift.y * f
        )
    }
}
for (label, turns, rx, ry, drift) in [
    ("a full ring", 1.0, CGFloat(20), CGFloat(20), CGPoint.zero),
    ("a small ring", 1.0, 12, 12, .zero),
    ("a ring that overshoots", 1.3, 30, 30, .zero),
    ("a ring and a half", 1.5, 25, 25, .zero),
    ("a ring lifted short", 0.85, 20, 20, .zero),
    ("a wide oval", 1.15, 35, 18, .zero),
    ("a tall oval", 1.15, 15, 30, .zero),
    ("a ring that drifts", 1.1, 22, 22, CGPoint(x: 12, y: -10)),
] {
    var misses: [String] = []
    for clockwise in [true, false] {
        for k in 0..<8 {
            let path = globeRing(clockwise: clockwise, startAngle: Double(k) * .pi / 4, turns: turns, rx: rx, ry: ry, drift: drift)
            let result = globeStroke(path)
            if result != "globeCircle" { misses.append("\(clockwise ? "cw" : "ccw") from \(k * 45)°: \(result)") }
        }
    }
    expect("\(label) flips the keyboard both ways round", misses.joined(separator: "; "), "")
}
let curvedSwipeUp = (1...16).map { i -> CGPoint in
    let t = CGFloat(i) / 16
    return CGPoint(x: 15 * sin(.pi * t), y: -50 * t)
}
expect("a swipe up that bows is still a resize", globeStroke(curvedSwipeUp), "globeSwipeUp")
let outLeg: [CGPoint] = (1...12).map { CGPoint(x: -CGFloat($0) * 4, y: 0) }
let roundedTurn: [CGPoint] = (1...6).map { (i: Int) -> CGPoint in
    let a = CGFloat.pi * CGFloat(i) / 6
    return CGPoint(x: -48 - 6 * sin(a), y: -6 + 6 * cos(a))
}
let backLeg: [CGPoint] = (0...11).reversed().map { CGPoint(x: -CGFloat($0) * 4, y: -12) }
let roundedOutAndBack: [CGPoint] = outLeg + roundedTurn + backLeg
expect("an out-and-back with a rounded turn still toggles split", globeStroke(roundedOutAndBack), "globeBackAndForth")

print("resizing takes a deliberate swipe from the diamond itself")
func diamondStroke(from offset: CGPoint, dy: CGFloat, resize: Bool = false) -> GestureResult {
    let engine = makeEngine()
    let diamond = CGRect(x: keyWidth - 20, y: keyHeight - 20, width: 40, height: 40)
    if resize { engine.updateResizeRegion(diamond) } else { engine.updateGlobeRegion(diamond) }
    let start = CGPoint(x: diamond.midX + offset.x, y: diamond.midY + offset.y)
    engine.touchBegan(at: start)
    for i in 1..<8 { engine.touchMoved(to: CGPoint(x: start.x, y: start.y + dy * CGFloat(i) / 8)) }
    return engine.touchEnded(at: CGPoint(x: start.x, y: start.y + dy))
}
func special(_ r: GestureResult) -> String {
    if case .specialSwipe(let s) = r { return "\(s)" }
    return "<not special>"
}
expect("a long swipe up from the globe grows the keyboard", special(diamondStroke(from: .zero, dy: -45)), "globeSwipeUp")
expect("a long swipe down from the globe shrinks it", special(diamondStroke(from: .zero, dy: 45)), "globeSwipeDown")
expect("a short flick up from the globe doesn't resize", special(diamondStroke(from: .zero, dy: -25)), "<not special>")
expect("a short flick up from the bottom diamond doesn't resize", special(diamondStroke(from: .zero, dy: -25, resize: true)), "<not special>")
expect("nor does it fire the diamond's tap", "\(diamondStroke(from: .zero, dy: -25, resize: true))", "none")
expect("a long swipe up from the bottom diamond grows the keyboard", special(diamondStroke(from: .zero, dy: -45, resize: true)), "globeSwipeUp")
// The hit square's corner lies on the top-left key, outside the diamond.
expect("a swipe up from the square's corner is the letter key's", special(diamondStroke(from: CGPoint(x: -17, y: -17), dy: -45)), "<not special>")
expect("same for the bottom diamond", special(diamondStroke(from: CGPoint(x: -17, y: -17), dy: -45, resize: true)), "<not special>")
// Build 105: four swipes down from the drawn globe typed "Ldld". The drawn
// diamond reaches about 25pt from its centre on this 40pt hit square; only
// the inner 15pt used to count, and everything else went to the letters.
expect("a swipe down from the globe off its exact centre shrinks the keyboard", special(diamondStroke(from: CGPoint(x: 8, y: 8), dy: 45)), "globeSwipeDown")
expect("so does one from near the globe's lower-left edge", special(diamondStroke(from: CGPoint(x: -12, y: 10), dy: 45)), "globeSwipeDown")
expect("and from the globe's drawn tip, past the hit square", special(diamondStroke(from: CGPoint(x: 0, y: 24), dy: 45)), "globeSwipeDown")
expect("a swipe from just off the drawn globe is still the letter's", special(diamondStroke(from: CGPoint(x: 15, y: 15), dy: 45)), "<not special>")
expect("the bottom diamond keeps its inner area: a swipe from its edge is the letter's", special(diamondStroke(from: CGPoint(x: 8, y: 8), dy: -45, resize: true)), "<not special>")

print("a tap anywhere on the drawn mic diamond starts dictation")
// The bottom diamond owns strokes only near its centre (it also resizes), so
// a tap on the rest of it used to type the letter underneath. Its forgiving
// tap target is 0.52 of a key: 40pt × 0.52 / 0.44 ≈ 47pt here.
func micTap(at offset: CGPoint) -> String {
    let engine = makeEngine()
    let diamond = CGRect(x: keyWidth - 20, y: keyHeight - 20, width: 40, height: 40)
    engine.updateResizeRegion(diamond)
    let side: CGFloat = 47
    engine.updateForgivingCommandRegions([
        GridPosition(row: 3, col: 3): CGRect(x: diamond.midX - side / 2, y: diamond.midY - side / 2, width: side, height: side)
    ])
    let point = CGPoint(x: diamond.midX + offset.x, y: diamond.midY + offset.y)
    engine.touchBegan(at: point)
    if case .tap(let pos) = engine.touchEnded(at: point) { return "\(pos.row),\(pos.col)" }
    return "<not a tap>"
}
expect("a tap at the mic's centre", micTap(at: .zero), "3,3")
expect("a tap on the mic's edge, off its centre", micTap(at: CGPoint(x: 8, y: 8)), "3,3")
expect("a tap near the mic's left tip", micTap(at: CGPoint(x: -20, y: 2)), "3,3")
expect("a tap just off the drawn mic is the letter's", micTap(at: CGPoint(x: 15, y: 15)) == "3,3" ? "mic" : "letter", "letter")

print("holding a letter offers its accents")
expect("e hold: number first, then accents", HoldPicker.choicesForHeldKey(letter: "e", number: "8").joined(), "8éèêëēėę")
expect("h has no accents, so only its number", HoldPicker.choicesForHeldKey(letter: "h", number: "4").joined(), "4")
expect("capital A gets capital accents", Diacritics.variants(of: "A").joined(), "ÀÁÂÄÆÃÅĀ")
expect("capital S drops ß, which has no one-letter capital", Diacritics.variants(of: "S").joined(), "ŚŠŞ")
expect("every swiped letter with accents is on the default layout",
       Diacritics.variants.keys.filter { letter in
           !KeyboardLayoutData.letterGrid.flatMap { $0 }.contains { $0.tap == letter || $0.swipes.values.contains(letter) }
       }.sorted().joined(), "")
var picker = HoldPicker(choices: ["8", "é", "è", "ê"], anchor: CGPoint(x: 100, y: 50), cellWidth: 38)
expect("strip opens on the number", picker.selected ?? "", "8")
picker.track(CGPoint(x: 112, y: 50))
expect("a small wobble keeps the number", picker.selected ?? "", "8")
picker.track(CGPoint(x: 138, y: 30))
expect("one cell right picks é", picker.selected ?? "", "é")
picker.track(CGPoint(x: 400, y: 50))
expect("sliding past the end stops on the last choice", picker.selected ?? "", "ê")
picker.track(CGPoint(x: -200, y: 50))
expect("sliding past the start stops on the first choice", picker.selected ?? "", "8")

print("a held swipe knows its letter before lifting")
func held(on key: GridPosition, degrees: Double, length: CGFloat) -> String {
    let engine = makeEngine()
    let centre = CGPoint(x: CGFloat(key.col) * keyWidth + keyWidth / 2, y: CGFloat(key.row) * keyHeight + keyHeight / 2)
    let radians = degrees * .pi / 180
    let end = CGPoint(x: centre.x + CGFloat(cos(radians)) * length, y: centre.y - CGFloat(sin(radians)) * length)
    engine.touchBegan(at: centre)
    var travelled: CGFloat = 4
    while travelled < length {
        engine.touchMoved(to: CGPoint(x: centre.x + CGFloat(cos(radians)) * travelled, y: centre.y - CGFloat(sin(radians)) * travelled))
        travelled += 4
    }
    let peek = typed(engine.provisionalResult(at: end))
    let still = engine.hasActiveGesture ? "" : " (gesture was ended)"
    return peek + still
}
expect("o held after swiping left is c", held(on: oKey, degrees: 180, length: committed), "c")
expect("o held after swiping up is u", held(on: oKey, degrees: 90, length: committed), "u")
expect("e held without moving is e", held(on: eKey, degrees: 0, length: 0), "e")

print("split choice remembered per screen")
do {
    func kind(_ w: CGFloat, _ h: CGFloat, regular: Bool = false) -> String {
        ScreenConfiguration.classify(screenSize: CGSize(width: w, height: h), bothSizeClassesRegular: regular).rawValue
    }
    expect("closed foldable / iPhone upright is small portrait", kind(393, 852), "smallPortrait")
    expect("iPhone sideways is small landscape", kind(852, 393), "smallLandscape")
    expect("unfolded inner screen upright is large portrait", kind(669, 900), "largePortrait")
    expect("unfolded inner screen sideways is large landscape", kind(900, 669), "largeLandscape")
    expect("regular size classes count as large", kind(500, 800, regular: true), "largePortrait")

    func eff(_ base: SplitKeyboardMode, _ c: ScreenConfiguration?, _ saved: [String: Bool] = [:]) -> String {
        SplitPreference.effectiveMode(base: base, configuration: c, savedChoices: saved).rawValue
    }
    expect("large screens split by default, upright too", eff(.wideScreens, .largePortrait), "always")
    expect("large landscape splits by default", eff(.wideScreens, .largeLandscape), "always")
    expect("small portrait keeps the wide-screen rule", eff(.wideScreens, .smallPortrait), "wideScreens")
    expect("unknown screen keeps the app setting", eff(.wideScreens, nil), "wideScreens")
    expect("app setting Off stays off on large screens", eff(.off, .largeLandscape), "off")
    let saved = ["largePortrait": false, "smallPortrait": true]
    expect("a saved single wins on its screen", eff(.wideScreens, .largePortrait, saved), "off")
    expect("a saved split wins on its screen", eff(.off, .smallPortrait, saved), "always")
    expect("other screens ignore that choice", eff(.wideScreens, .largeLandscape, saved), "always")
}

print("tool column wheel")
do {
    let count = ToolColumnItem.items(emoji: EmojiUsage.defaults).count
    expect("5 tools + 12 emoji + all emoji", "\(count)", "18")
    // Default keyboard: 294pt tall, 72pt key rows, 2pt gaps, so a row is 74pt.
    let h: CGFloat = 294, row: CGFloat = 74, gap: CGFloat = 2
    expect("at rest four cells fill the column exactly", "\(4 * row - gap)", "294.0")
    let maxOffset = ToolColumnMetrics.maxOffset(itemCount: count, rowHeight: row, gap: gap, height: h)
    expect("the end rests on a whole row", "\(maxOffset)", "1036.0") // 14 rows down
    expect("top row at rest is undo, beside the a row", "\(ToolColumnMetrics.index(atY: 20, offset: 0, rowHeight: row, itemCount: count) ?? -1)", "0")
    expect("fourth row at rest is copy, beside the space bar", "\(ToolColumnMetrics.index(atY: 250, offset: 0, rowHeight: row, itemCount: count) ?? -1)", "3")
    expect("scrolled one row, the top is redo", "\(ToolColumnMetrics.index(atY: 20, offset: row, rowHeight: row, itemCount: count) ?? -1)", "1")
    expect("slow release snaps to the nearest row", "\(ToolColumnMetrics.resting(offset: 120, velocity: 0, rowHeight: row, maxOffset: maxOffset))", "148.0")
    expect("a flick carries on", "\(ToolColumnMetrics.resting(offset: 74, velocity: 1000, rowHeight: row, maxOffset: maxOffset))", "296.0")
    expect("a flick never passes the end", "\(ToolColumnMetrics.resting(offset: 800, velocity: 5000, rowHeight: row, maxOffset: maxOffset))", "1036.0")
    expect("pulling above the top gives way slowly", "\(ToolColumnMetrics.dragged(-30, maxOffset: maxOffset))", "-10.0")
}

print("tool column width")
do {
    func res(_ available: CGFloat, _ mode: ToolColumnConfig.SpareWidth = .twoColumns) -> String {
        let r = ToolColumnLayout.resolve(available: available, mode: mode, gap: 2)
        return "\(r.columns)x\(Int(r.width.rounded()))+\(Int(r.stripe.rounded()))"
    }
    expect("exactly one column: no stripe", res(92), "1x92+0")
    expect("narrower than one: the column shrinks", res(80), "1x80+0")
    expect("a little over: stripe shared by both sides", res(110), "1x92+18")
    func trim(_ available: CGFloat, slack: CGFloat) -> String {
        let r = ToolColumnLayout.resolve(available: available, mode: .twoColumns, gap: 2, railSlack: slack)
        return "\(r.columns)x\(Int(r.width.rounded()))+\(Int(r.stripe.rounded())) rail-\(Int(r.railTrim.rounded()))"
    }
    expect("rail gives up width so two columns fit", trim(104, slack: 28), "2x122+0 rail-18")
    expect("rail can't give enough: one column, stripe", trim(104, slack: 10), "1x92+12 rail-0")
    expect("two columns already fit: rail untouched", trim(130, slack: 28), "2x130+0 rail-0")
    expect("always one never trims the rail", "\(ToolColumnLayout.resolve(available: 104, mode: .oneColumn, gap: 2, railSlack: 28).railTrim)", "0.0")
    expect("two 60pt cells fit: two columns", res(122), "2x122+0")
    expect("two columns grow to two full cells", res(175), "2x175+0")
    expect("past two full cells: stripe again", res(250), "2x186+64")
    expect("always one: the rest is stripe", res(175, .oneColumn), "1x92+83")
    expect("widen: no stripe", res(175, .widen), "1x175+0")
    expect("rows round up", "\(ToolColumnLayout.rowCount(itemCount: 17, columns: 2))", "9")
    func idx(_ x: CGFloat, _ y: CGFloat) -> String {
        "\(ToolColumnLayout.index(at: CGPoint(x: x, y: y), offset: 0, rowHeight: 74, width: 150, columns: 2, itemCount: 17) ?? -1)"
    }
    expect("two columns: left of the first row is undo", idx(20, 20), "0")
    expect("two columns: right of the first row is redo", idx(130, 20), "1")
    expect("two columns: second row right is copy", idx(130, 90), "3")
    expect("past the last item: nothing", idx(130, 8 * 74 + 10), "-1")
}

print("landscape key widening")
do {
    // Duo cover screen sideways: 528pt input view, 57pt keys, 1.15 cap = 65pt.
    func kw(_ width: CGFloat, _ height: CGFloat, _ mode: ToolColumnConfig.SpareWidth = .twoColumns) -> String {
        let base = min(height * 1.15, width)
        let k = LandscapeKeyWidening.keyWidth(
            totalWidth: width, keyHeight: height, baseKeyWidth: base.rounded(.down),
            minimumRailWidth: 60, mode: mode, spacing: 2
        )
        let left = width - (k * 4 + 2 * 4)
        let r = ToolColumnLayout.resolve(available: left, mode: mode, gap: 2)
        return "\(Int(k)) \(r.columns)x\(Int(r.width.rounded()))+\(Int(r.stripe.rounded()))"
    }
    expect("cover screen: keys widen until two tool cells fit", kw(528, 57), "83 2x186+2")
    expect("one column: keys stop at 1.6:1, the rest stays stripe", kw(528, 57, .oneColumn), "91 1x92+64")
    expect("widen keeps the capped keys", kw(528, 57, .widen), "65 1x260+0")
    expect("no room to spare: keys stay as they are", kw(300, 57), "65 1x32+0")
}

print("tool column settings")
do {
    func names(_ items: [ToolColumnItem]) -> String {
        items.map { item -> String in
            switch item {
            case .undo: return "U"
            case .redo: return "R"
            case .paste: return "P"
            case .copy: return "C"
            case .select: return "S"
            case .selectionCut, .selectionCopy, .selectionDelete, .selectionDone: return "!"
            case .allEmoji: return "*"
            case .emoji(let e): return e
            }
        }.joined()
    }
    var config = ToolColumnConfig.default
    config.recentCount = 3
    expect("default order, all emoji last", names(config.items(recents: ["😂", "❤️", "👍", "🙏"])), "URPCS😂❤️👍*")
    config.pinnedEmoji = ["👍", "🍕"]
    expect("pinned before recents, not repeated", names(config.items(recents: ["😂", "👍", "❤️", "🙏"])), "URPCS👍🍕😂❤️🙏*")
    config.slots.insert(config.slots.remove(at: 6), at: 0) // most-used first
    config.slots[4].isOn = false // copy, fifth after the move
    expect("reordered, copy hidden", names(config.items(recents: ["😂"])), "😂URPS👍🍕*")
    var broken = ToolColumnConfig.default
    broken.slots = [ToolColumnConfig.Slot(entry: .redo, isOn: false), ToolColumnConfig.Slot(entry: .redo, isOn: true)]
    broken.recentCount = 99
    let fixed = broken.normalized()
    expect("normalize drops duplicates and adds missing entries", fixed.slots.map(\.entry.rawValue).joined(separator: ","), "undo,redo,paste,copy,select,pinnedEmoji,recentEmoji")
    var beforeSelect = ToolColumnConfig.default
    beforeSelect.slots = [.recentEmoji, .undo, .copy, .redo, .paste, .pinnedEmoji].map { ToolColumnConfig.Slot(entry: $0, isOn: true) }
    expect("select, new in this version, goes in after copy", beforeSelect.normalized().slots.map(\.entry.rawValue).joined(separator: ","), "recentEmoji,undo,copy,select,redo,paste,pinnedEmoji")
    expect("normalize keeps the count in range", "\(fixed.recentCount)", "24")

    // Saved before the hide bar existed: everything else is kept, bar shown.
    var older = ToolColumnConfig.default
    older.recentCount = 5
    older.showsHideBar = false
    var json = try! JSONSerialization.jsonObject(with: try! JSONEncoder().encode(older)) as! [String: Any]
    json.removeValue(forKey: "showsHideBar")
    let loaded = try! JSONDecoder().decode(ToolColumnConfig.self, from: try! JSONSerialization.data(withJSONObject: json))
    expect("older settings keep their count", "\(loaded.recentCount)", "5")
    expect("older settings show the hide bar", "\(loaded.showsHideBar)", "true")
    older.showsHideBar = false
    let roundTrip = try! JSONDecoder().decode(ToolColumnConfig.self, from: try! JSONEncoder().encode(older))
    expect("a hidden hide bar stays hidden", "\(roundTrip.showsHideBar)", "false")

    // Saved before the settings bar existed: bar shown, hide bar kept as saved.
    var noGear = ToolColumnConfig.default
    noGear.showsHideBar = false
    var gearJSON = try! JSONSerialization.jsonObject(with: try! JSONEncoder().encode(noGear)) as! [String: Any]
    gearJSON.removeValue(forKey: "showsSettingsBar")
    let gearLoaded = try! JSONDecoder().decode(ToolColumnConfig.self, from: try! JSONSerialization.data(withJSONObject: gearJSON))
    expect("older settings show the settings bar", "\(gearLoaded.showsSettingsBar)", "true")
    expect("older settings keep the hide bar choice", "\(gearLoaded.showsHideBar)", "false")
    noGear.showsSettingsBar = false
    let gearTrip = try! JSONDecoder().decode(ToolColumnConfig.self, from: try! JSONEncoder().encode(noGear)).normalized()
    expect("a hidden settings bar stays hidden", "\(gearTrip.showsSettingsBar)", "false")
}

print("emoji picker")
do {
    let layout = EmojiPickerLayout(size: CGSize(width: 300, height: 240), sections: [["a", "b"], Array(repeating: "x", count: 15)])
    expect("seven 42pt cells fit across 300pt", "\(layout.columns)", "7")
    expect("each section starts on its own row", layout.sectionStartRows.map(String.init).joined(separator: ","), "0,1")
    expect("rows in total", "\(layout.rowCount)", "4")
    expect("tap on the first cell", layout.emoji(at: CGPoint(x: 10, y: 10), offset: 0) ?? "-", "a")
    expect("tap past a short section's end", layout.emoji(at: CGPoint(x: 200, y: 10), offset: 0) ?? "-", "-")
    expect("second section, first row", layout.emoji(at: CGPoint(x: 10, y: 50), offset: 0) ?? "-", "x")
    expect("the bar: ABC on the left", "\(layout.barTarget(at: CGPoint(x: 10, y: 230)) == .abc)", "true")
    expect("the bar: backspace on the right", "\(layout.barTarget(at: CGPoint(x: 290, y: 230)) == .backspace)", "true")
    expect("the bar: second tab", "\(layout.barTarget(at: CGPoint(x: 250, y: 230)) == .category(1))", "true")
    expect("catalog has smileys", "\(EmojiCatalog.categories.first?.emoji.contains("😂") == true)", "true")
    expect("the bar: search beside ABC", "\(layout.barTarget(at: CGPoint(x: 70, y: 230)) == .search)", "true")
    expect("the bar: first tab after search", "\(layout.barTarget(at: CGPoint(x: 95, y: 230)) == .category(0))", "true")
}

print("emoji search")
do {
    let pool = EmojiCatalog.categories.flatMap(\.emoji)
    func first(_ query: String, _ count: Int = 1) -> String {
        EmojiSearch.results(for: query, in: pool).prefix(count).joined()
    }
    expect("cat finds the cat before cat faces", first("cat"), "🐈")
    expect("every hit for cat has cat in its name",
           "\(EmojiSearch.results(for: "cat", in: pool).allSatisfy { EmojiSearch.words(for: $0).contains { $0.hasPrefix("cat") } })", "true")
    expect("a prefix finds the word", "\(EmojiSearch.results(for: "pizz", in: pool).contains("🍕"))", "true")
    expect("case does not matter", first("PIZZA"), "🍕")
    expect("two words narrow it down", "\(EmojiSearch.results(for: "joy tears", in: pool).first ?? "-")", "😂")
    expect("everyday words: lol", "\(EmojiSearch.results(for: "lol", in: pool).contains("😂"))", "true")
    expect("everyday words: love finds the red heart", "\(EmojiSearch.results(for: "love", in: pool).contains("❤️"))", "true")
    expect("thumbs up", first("thumbs up"), "👍")
    expect("filler words are not names", "\(EmojiSearch.words(for: "😂").contains("with"))", "false")
    expect("nothing for nonsense", "\(EmojiSearch.results(for: "qqzx", in: pool).count)", "0")
    expect("blank query finds nothing", "\(EmojiSearch.results(for: "  ", in: pool).count)", "0")
    expect("most-used wins a tie", EmojiSearch.results(for: "heart", in: ["💜", "💙"] + pool).prefix(2).joined(), "💜💙")
    expect("no duplicates from recents", "\(Set(EmojiSearch.results(for: "fire", in: ["🔥"] + pool)).count == EmojiSearch.results(for: "fire", in: ["🔥"] + pool).count)", "true")

    let layout = EmojiSearchLayout(size: CGSize(width: 130, height: 300), results: ["a", "b", "c", "d"])
    expect("three 40pt cells across a 130pt column", "\(layout.columns)", "3")
    expect("the field on top", "\(layout.target(at: CGPoint(x: 60, y: 10), offset: 0) == .field)", "true")
    expect("Done at the foot", "\(layout.target(at: CGPoint(x: 60, y: 290), offset: 0) == .done)", "true")
    expect("first match under the field", "\(layout.target(at: CGPoint(x: 10, y: 40), offset: 0) == .emoji("a"))", "true")
    expect("second row", "\(layout.target(at: CGPoint(x: 10, y: 80), offset: 0) == .emoji("d"))", "true")
    expect("past the last match", "\(layout.target(at: CGPoint(x: 60, y: 80), offset: 0) == nil)", "true")
    expect("few matches do not scroll", "\(layout.maxOffset)", "0.0")
}

print("emoji ranking")
expect("unused: the default order", EmojiUsage.ranked(counts: [:]).joined(), EmojiUsage.defaults.joined())
expect("most-picked first, ties keep the default order",
       EmojiUsage.ranked(counts: ["🔥": 3, "🙏": 3, "😂": 1]).prefix(4).joined(), "🙏🔥😂❤️")

print("undo history")
func steps(_ h: EditHistory) -> String {
    h.undoStack.map { edit -> String in
        switch edit { case .inserted(let t): return "+" + t; case .deleted(let t): return "-" + t }
    }.joined(separator: "|")
}
do {
    var h = EditHistory()
    for c in "hello " { h.recordInsert(String(c)) }
    for c in "wor" { h.recordInsert(String(c)) }
    expect("a word and its space are one step", steps(h), "+hello |+wor")
    h.recordInsert("PASTED TEXT")
    h.recordInsert("x")
    expect("a paste is its own step", steps(h), "+hello |+wor|+PASTED TEXT|+x")
    var d = EditHistory()
    for c in "dlrow olleh" { d.recordDelete(String(c)) } // backspacing "hello world" from the end
    expect("backspace runs group by word", steps(d), "-world|-hello ")
    let undone = d.takeUndo()
    expect("undo takes the last step", "\(undone.map { "\($0)" } ?? "nil")", "deleted(\"hello \")")
    expect("and offers it to redo", "\(d.canRedo)", "true")
    d.recordInsert("a")
    expect("new typing clears redo", "\(d.canRedo)", "false")
}

print("space bar cursor control")
do {
    /// Plays `points` at `dt` seconds apart and returns the moves it caused.
    func play(_ points: [CGPoint], dt: TimeInterval, holdFirst: TimeInterval = 0) -> (moves: [String], tracker: SpaceCursorTracker) {
        var tracker = SpaceCursorTracker()
        tracker.begin(at: points[0], time: 0)
        var moves: [String] = []
        for (i, p) in points.dropFirst().enumerated() {
            switch tracker.observe(p, time: holdFirst + dt * Double(i + 1)) {
            case .characters(let n): moves.append("c\(n)")
            case .words(let n): moves.append("w\(n)")
            case .lines(let n): moves.append("l\(n)")
            case nil: break
            }
        }
        return (moves, tracker)
    }
    func line(_ from: CGPoint, _ to: CGPoint, steps: Int = 10) -> [CGPoint] {
        (0...steps).map { i in
            let t = CGFloat(i) / CGFloat(steps)
            return CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
        }
    }
    let o = CGPoint(x: 200, y: 330)

    // Quick flick: nothing live, GestureEngine handles it on lift.
    let flick = play(line(o, CGPoint(x: 160, y: 332)), dt: 0.012)
    expect("a quick flick moves nothing while down", flick.moves.joined(separator: ","), "")
    expect("a quick flick leaves the lift to the engine", "\(flick.tracker.didMoveCursor)", "false")

    // Quick back-and-forth: one word in the first leg's direction.
    let leftBack = play(line(o, CGPoint(x: 165, y: 331), steps: 6) + line(CGPoint(x: 165, y: 331), CGPoint(x: 200, y: 330), steps: 6).dropFirst(), dt: 0.012)
    expect("quick left-and-back moves a word left", leftBack.moves.joined(separator: ","), "w-1")
    let rightBack = play(line(o, CGPoint(x: 235, y: 331), steps: 6) + line(CGPoint(x: 235, y: 331), o, steps: 6).dropFirst(), dt: 0.012)
    expect("quick right-and-back moves a word right", rightBack.moves.joined(separator: ","), "w1")
    var wiggle = [o]
    for _ in 0..<3 {
        wiggle += line(o, CGPoint(x: 235, y: 330), steps: 4).dropFirst()
        wiggle += line(CGPoint(x: 235, y: 330), o, steps: 4).dropFirst()
    }
    expect("three wiggles move three words", play(wiggle, dt: 0.01).moves.joined(separator: ","), "w1,w1,w1")

    // Circles: clockwise right, counter-clockwise left (screen y is down).
    func circle(clockwise: Bool, startAngle: Double, turns: Double = 1.1, r: CGFloat = 22) -> [CGPoint] {
        let center = CGPoint(x: o.x - r * CGFloat(cos(startAngle)), y: o.y - r * CGFloat(sin(startAngle)))
        let n = Int(36 * turns)
        return (0...n).map { i in
            let a = startAngle + (clockwise ? 1 : -1) * 2 * .pi * Double(i) / 36
            return CGPoint(x: center.x + r * CGFloat(cos(a)), y: center.y + r * CGFloat(sin(a)))
        }
    }
    expect("clockwise circle from the top moves right", play(circle(clockwise: true, startAngle: -.pi / 2), dt: 0.008).moves.first ?? "", "w1")
    expect("clockwise circle from the bottom moves right", play(circle(clockwise: true, startAngle: .pi / 2), dt: 0.008).moves.first ?? "", "w1")
    expect("counter-clockwise circle from the top moves left", play(circle(clockwise: false, startAngle: -.pi / 2), dt: 0.008).moves.first ?? "", "w-1")
    expect("counter-clockwise circle from the bottom moves left", play(circle(clockwise: false, startAngle: .pi / 2), dt: 0.008).moves.first ?? "", "w-1")

    expect("a small clockwise circle moves right", play(circle(clockwise: true, startAngle: -.pi / 2, r: 15), dt: 0.008).moves.first ?? "", "w1")
    expect("a small counter-clockwise circle moves left", play(circle(clockwise: false, startAngle: 0, r: 15), dt: 0.008).moves.first ?? "", "w-1")

    // Slow drag: trackpad, one character per 10pt once past the dead zone.
    let slow = play(line(o, CGPoint(x: 260, y: 333), steps: 30), dt: 0.03)
    let total = slow.moves.compactMap { Int($0.dropFirst()) }.reduce(0, +)
    expect("a slow 60pt drag moves the cursor live", "\(slow.tracker.mode)", "trackpad")
    expect("a slow 60pt drag moves about 5 characters", "\(total)", "5")
    let back = play(line(o, CGPoint(x: 260, y: 330), steps: 20) + line(CGPoint(x: 260, y: 330), CGPoint(x: 230, y: 330), steps: 10).dropFirst(), dt: 0.03)
    expect("trackpad follows the finger back", "\(back.moves.compactMap { Int($0.dropFirst()) }.reduce(0, +))", "1")
    expect("trackpad does not turn reversals into words", "\(back.moves.contains { $0.hasPrefix("w") })", "false")

    // Hold, then drag.
    let held = play(line(o, CGPoint(x: 170, y: 330), steps: 10), dt: 0.02, holdFirst: 0.4)
    expect("hold then drag left moves characters left", "\(held.moves.compactMap { Int($0.dropFirst()) }.reduce(0, +))", "-2")

    // A held press whose thumb rolls a little still types a space.
    let roll = play(line(o, CGPoint(x: 211, y: 334), steps: 10), dt: 0.05)
    expect("a slow roll inside the dead zone moves nothing", "\(roll.tracker.didMoveCursor)", "false")

    // Swipe up and swipe up-and-back stay the engine's.
    let up = play(line(o, CGPoint(x: 206, y: 270), steps: 10), dt: 0.04)
    expect("a slow swipe up is vetoed", "\(up.tracker.mode)", "vetoed")
    let upBack = play(line(o, CGPoint(x: 204, y: 270), steps: 6) + line(CGPoint(x: 204, y: 270), o, steps: 6).dropFirst(), dt: 0.015)
    expect("swipe up and back is vetoed", "\(upBack.tracker.mode)", "vetoed")
    expect("swipe up and back moves nothing", upBack.moves.joined(separator: ","), "")
}

print("\nspace bar joystick")
do {
    let o = CGPoint(x: 200, y: 330)
    func describe(_ move: SpaceCursorTracker.Move?) -> String? {
        switch move {
        case .characters(let n): return "c\(n)"
        case .words(let n): return "w\(n)"
        case .lines(let n): return "l\(n)"
        case nil: return nil
        }
    }
    /// Holds still for `hold` seconds (ticking), then plays `points` `dt`
    /// apart with a tick between samples, then rests on the last point for
    /// `rest` seconds.
    func joystick(_ points: [CGPoint], hold: TimeInterval = 0.35, dt: TimeInterval = 0.02, rest: TimeInterval = 0, roomBelow: CGFloat = .infinity) -> (moves: [String], tracker: SpaceCursorTracker) {
        var t = SpaceCursorTracker()
        t.begin(at: o, time: 0, roomBelow: roomBelow)
        var moves: [String] = []
        var time: TimeInterval = 0
        while time < hold { time += 0.02; if let m = describe(t.tick(time: time)) { moves.append(m) } }
        for p in points {
            time += dt
            if let m = describe(t.observe(p, time: time)) { moves.append(m) }
            if let m = describe(t.tick(time: time)) { moves.append(m) }
        }
        let end = time + rest
        while time < end { time += 0.02; if let m = describe(t.tick(time: end > time ? time : end)) { moves.append(m) } }
        return (moves, t)
    }
    func path(_ to: CGPoint, steps: Int = 8) -> [CGPoint] {
        (1...steps).map { i in
            let f = CGFloat(i) / CGFloat(steps)
            return CGPoint(x: o.x + (to.x - o.x) * f, y: o.y + (to.y - o.y) * f)
        }
    }
    var still = SpaceCursorTracker()
    still.begin(at: o, time: 0)
    _ = still.tick(time: 0.2)
    expect("the joystick is closed before the hold is long enough", "\(still.mode)", "undecided")
    _ = still.tick(time: 0.32)
    expect("a still hold opens the joystick with no sample", "\(still.mode)", "joystick")
    expect("opening it moves nothing, so lifting still types a space", "\(still.didMoveCursor)", "false")

    let up = joystick(path(CGPoint(x: 202, y: 300)))
    expect("leaning up moves one line up at once", up.moves.joined(separator: ","), "l-1")
    expect("a lean up after the hold is never vetoed", "\(up.tracker.mode)", "joystick")
    let down = joystick(path(CGPoint(x: 199, y: 352)))
    expect("leaning down moves one line down", down.moves.joined(separator: ","), "l1")
    let lowThumb = joystick(path(CGPoint(x: 200, y: 341)), roomBelow: 12)
    expect("a thumb near the bottom edge leans down a little less", lowThumb.moves.joined(separator: ","), "l1")

    let heldUp = joystick(path(CGPoint(x: 200, y: 305)), rest: 1.0)
    expect("a gentle lean held 1s repeats about every 0.35s", "\(heldUp.moves.count)", "3")
    let farUp = joystick(path(CGPoint(x: 200, y: 260)), rest: 1.0)
    expect("a far lean repeats faster", "\(farUp.moves.count >= 8)", "true")

    let side = joystick(path(CGPoint(x: 240, y: 334)))
    expect("side to side inside the band scrubs characters", "\(side.moves.compactMap { $0.hasPrefix("c") ? Int($0.dropFirst()) : nil }.reduce(0, +))", "3")
    expect("and moves no lines", "\(side.moves.contains { $0.hasPrefix("l") })", "false")

    let upThenSide = joystick(path(CGPoint(x: 200, y: 300)) + [CGPoint(x: 200, y: 330), CGPoint(x: 205, y: 330), CGPoint(x: 230, y: 330)])
    expect("back in the band scrubs from where it came back", upThenSide.moves.joined(separator: ","), "l-1,c1")

    var moving = SpaceCursorTracker()
    moving.begin(at: o, time: 0)
    for (i, point) in path(CGPoint(x: 260, y: 332), steps: 30).enumerated() {
        let time = 0.03 * Double(i + 1)
        _ = moving.tick(time: time)
        _ = moving.observe(point, time: time)
    }
    expect("a slow drag from the start is still the trackpad", "\(moving.mode)", "trackpad")
}

print("\nline up and down")
do {
    func p(_ d: Int, _ text: String) -> String {
        let parts = text.components(separatedBy: "|")
        let plan = LineMotion.plan(direction: d, before: parts[0], after: parts[1])
        return "\(plan.offset)" + (plan.column.map { " col \($0)" } ?? "")
    }
    expect("up keeps the column", p(-1, "one\nhello\nab|cd"), "-6")
    expect("up onto a shorter line goes to its end", p(-1, "x\nhi\nabcdef|"), "-7")
    expect("up on the first line goes to its start", p(-1, "abc|def"), "-3")
    expect("up with the line above maybe cut short reads again", p(-1, "hello\nab|"), "-3 col 2")
    expect("then it reaches the column", "\(LineMotion.columnOffset(direction: -1, column: 2, before: "xx\nhello", after: "\nab"))", "-3")
    expect("down keeps the column", p(1, "ab|cd\nhello\nz"), "5")
    expect("down onto a shorter line goes to its end", p(1, "abcdef|\nhi\n"), "3")
    expect("down on the last line goes to its end", p(1, "ab|cdef"), "4")
    expect("down with the line below maybe cut short reads again", p(1, "ab|\nhello"), "1 col 2")
    expect("then it reaches the column", "\(LineMotion.columnOffset(direction: 1, column: 2, before: "ab\n", after: "hello"))", "2")
    expect("an emoji counts twice in the offset", p(-1, "x\nb😀\na|"), "-4")
}

print("\nkeyboard selection")
do {
    var s = KeyboardSelection()
    expect("a fresh selection is empty", s.text(before: "hello", after: " world") ?? "nil", "")
    s.cursorMoved(by: -3)
    s.cursorMoved(by: -2)
    expect("moving left selects what is after the cursor", s.text(before: "", after: "hello world") ?? "nil", "hello")
    expect("removing it steps past it and deletes back", "\(s.removal(before: "", after: "hello world").map { "\($0.offset) \($0.deletes)" } ?? "nil")", "5 5")
    var r = KeyboardSelection()
    r.cursorMoved(by: 3)
    expect("an emoji is two units", r.text(before: "ab😀c", after: "") ?? "nil", "😀c")
    expect("removing it deletes two characters", "\(r.removal(before: "ab😀c", after: "").map { "\($0.offset) \($0.deletes)" } ?? "nil")", "0 2")
    expect("a selection past the text iOS handed over is unknown", r.text(before: "c", after: "") ?? "nil", "nil")
}

print("\nClipboard paste")
do {
    func r(_ access: Bool = true, s: String? = nil, u: URL? = nil, img: Bool = false, n: Int = 0) -> String {
        "\(ClipboardPaste.resolve(hasFullAccess: access, string: s, url: u, hasImages: img, itemCount: n))"
    }
    expect("text is typed", r(s: "hi", n: 1), "\(ClipboardPaste.text("hi"))")
    expect("a copied link is typed as its address", r(u: URL(string: "https://a.b/c"), n: 1), "\(ClipboardPaste.text("https://a.b/c"))")
    expect("an image shows the paste tip", r(img: true, n: 1), "\(ClipboardPaste.image)")
    expect("the image tip offers the hand-off only where it exists", ClipboardPaste.imageTip(canHandOff: false), ClipboardPaste.imageNotice)
    expect("a second tap on the hand-off tip switches keyboards", "\(ClipboardPaste.shouldHandOff(currentNotice: ClipboardPaste.imageHandOffNotice, canHandOff: true))", "true")
    expect("a first tap never switches keyboards", "\(ClipboardPaste.shouldHandOff(currentNotice: nil, canHandOff: true))", "false")
    expect("no hand-off before iOS 27", "\(ClipboardPaste.shouldHandOff(currentNotice: ClipboardPaste.imageHandOffNotice, canHandOff: false))", "false")
    expect("an image with a caption types the caption", r(s: "cap", img: true, n: 1), "\(ClipboardPaste.text("cap"))")
    expect("an empty clipboard says so", r(), "\(ClipboardPaste.notice(ClipboardPaste.emptyNotice))")
    expect("other content explains the system Paste", r(n: 1), "\(ClipboardPaste.notice(ClipboardPaste.otherNotice))")
    expect("no Full Access asks for it", r(false), "\(ClipboardPaste.notice(ClipboardPaste.noAccessNotice))")
}

print("\nSplit keyboard: a palm on the outer edge is not a second thumb")

/// A split (or single) keyboard driven by raw finger events, wired the way
/// KeyboardView wires it: mirror touches are shifted onto the primary half,
/// `TouchSequencer` picks the finger that types, the engine reads the stroke.
/// Keys are `kw` x 72pt with 2pt gaps; the rail and return corner run down
/// each half's outer edge.
final class SplitSim {
    let railOnRight: Bool
    let kw: CGFloat
    let rail: CGFloat
    let gridWidth: CGFloat
    let gridHeight: CGFloat
    let primaryGridX: CGFloat
    let primaryRailX: CGFloat
    let mirror: SplitMirrorLayout?
    let engine = GestureEngine()
    var sequencer = TouchSequencer<Int>()
    var offsets: [Int: CGFloat] = [:]
    var bridge: ActiveBridge = .none
    var text = ""
    /// The touch clock, in seconds. A finger landing with none down comes a
    /// typing beat after the last event; anything else a frame after it.
    var now: TimeInterval = 100
    var fingersDown: Set<Int> = []
    static let typingBeat: TimeInterval = 0.3
    static let frame: TimeInterval = 0.016
    /// When the current backspace gesture began, for the hold repeat.
    var backspaceSince: TimeInterval?
    /// Where the keyboard's own column of backspace and return is, as the
    /// keyboard hit-tests it.
    let edgeColumn: EdgeControlColumn
    let bottomRow: CGFloat = 60

    /// False replays build 111, which read a rail on a half's inner side
    /// (the left half's, on the right) like one under the hand.
    var knowsInnerRails = true

    /// `bleed` is the strip iOS leaves beside the input view on each side
    /// (iOS 26 landscape); the halves reach into it as the keyboard does.
    init(width: CGFloat, railOnRight: Bool, mode splitMode: SplitKeyboardMode, bleed: CGFloat = 0) {
        let reach = TrayReach.make(bleed: SplitHalfOffsets(left: bleed, right: bleed))
        let size = TrayReach.grow(sizing(splitMode, width: width), reach: reach.total, keyHeight: keyHeight)
        // The canvas runs into the strips; x = 0 is the reach's left edge.
        let canvasWidth = width + (size.isSplit ? reach.total : 0)
        self.railOnRight = railOnRight
        kw = size.keyWidth
        rail = size.railWidth
        gridWidth = size.keyWidth * 3 + 4
        gridHeight = keyHeight * 3 + 4
        let mirror = SplitMirrorLayout.make(
            enabled: size.isSplit, totalWidth: canvasWidth, keyWidth: size.keyWidth, spacing: 2,
            mainGridWidth: size.keyWidth * 3 + 4, railWidth: size.railWidth,
            primaryRailOnRight: railOnRight, mirrorRailOnRight: railOnRight
        )
        self.mirror = mirror
        let gridX = mirror?.primaryGridX ?? (railOnRight ? width - gridWidth - 2 - rail : rail + 2)
        primaryGridX = gridX
        primaryRailX = railOnRight ? gridX + gridWidth + 2 : gridX - 2 - rail
        edgeColumn = EdgeControlColumn.make(
            railOnRight: railOnRight, layoutOriginX: gridX, mainGridWidth: size.keyWidth * 3 + 4,
            spacing: 2, railWidth: size.railWidth, top: 0, gridBottom: keyHeight * 3 + 4,
            bottom: keyHeight * 3 + 4 + bottomRow
        )
        var regions: [GridPosition: CGRect] = [:]
        for row in 0..<3 {
            for col in 0..<3 {
                regions[GridPosition(row: row, col: col)] = CGRect(
                    x: primaryGridX + CGFloat(col) * (kw + 2), y: CGFloat(row) * (keyHeight + 2),
                    width: kw, height: keyHeight
                )
            }
        }
        engine.updateKeyRegions(regions)
        let letters = KeyboardLayoutData.letterGrid
        let overlay = KeyboardLayoutData.symbolOverlayGrid
        let labeled: (GridPosition) -> Set<SwipeDirection> = { pos in
            var directions = Set(letters[pos.row][pos.col].swipes.keys)
            if pos == GridPosition(row: 2, col: 0) { directions.insert(.bottomRight) }
            return directions
        }
        engine.labeledDirections = labeled
        engine.hiddenTargetDirections = { pos in
            Set(overlay[pos.row][pos.col].swipes.keys).subtracting(labeled(pos))
        }
        engine.hiddenTargetMinimumReach = { hiddenSymbolGate }
    }

    var half: CGFloat { min(kw, keyHeight) / 2 }

    func keyCentre(_ key: GridPosition, onMirror: Bool) -> CGPoint {
        let gridX = onMirror ? mirror!.gridX : primaryGridX
        return CGPoint(
            x: gridX + CGFloat(key.col) * (kw + 2) + kw / 2,
            y: CGFloat(key.row) * (keyHeight + 2) + keyHeight / 2
        )
    }

    /// A spot on the backspace rail of the given half.
    func railPoint(onMirror: Bool) -> CGPoint {
        CGPoint(x: (onMirror ? mirror!.railX : primaryRailX) + rail / 2, y: gridHeight * 0.6)
    }

    /// A spot on the return key of the given half.
    func returnPoint(onMirror: Bool) -> CGPoint {
        CGPoint(x: (onMirror ? mirror!.railX : primaryRailX) + rail / 2, y: gridHeight + bottomRow / 2)
    }

    /// KeyboardView.bridgeAt for the parts this keyboard has: the edge
    /// column through the keyboard's own hit test, then the space bar.
    private func classify(_ p: CGPoint) -> ActiveBridge {
        if let control = edgeColumn.control(at: p) { return control }
        if p.x >= primaryGridX, p.x <= primaryGridX + gridWidth, p.y >= gridHeight { return .space }
        return .none
    }

    /// Backspace's hold repeat (KeyboardView.BackspaceRepeater): one delete
    /// at 0.45s, then one every 0.09s.
    private func repeatedDeletes(heldFor held: TimeInterval) -> Int {
        held < 0.45 ? 0 : 1 + Int(((held - 0.45) / 0.09).rounded(.down))
    }

    private func deleteLast(_ count: Int) {
        for _ in 0..<count where !text.isEmpty { text.removeLast() }
    }

    func wait(_ seconds: TimeInterval) { now += seconds }

    /// `after` overrides the default time since the previous event.
    func touch(
        _ id: Int, _ phase: TouchSequencer<Int>.Phase, _ raw: CGPoint,
        radius: CGFloat = 12, after: TimeInterval? = nil
    ) {
        now += after ?? (phase == .began && fingersDown.isEmpty ? Self.typingBeat : Self.frame)
        let dx: CGFloat
        switch phase {
        case .began:
            dx = mirror?.offset(forX: raw.x) ?? 0
            offsets[id] = dx
            fingersDown.insert(id)
        case .moved:
            dx = offsets[id] ?? 0
        case .ended, .cancelled:
            dx = offsets.removeValue(forKey: id) ?? 0
            fingersDown.remove(id)
        }
        let point = CGPoint(x: raw.x + dx, y: raw.y)
        // The left half is the primary: its rail is on its inner side when
        // on the right, the right half's when on the left.
        let landing = TouchLanding(
            zone: classify(point).landingZone, onMirror: dx != 0, radius: radius,
            edgeOnInnerSide: knowsInnerRails && mirror != nil && railOnRight != (dx != 0)
        )
        let steps = sequencer.handle(
            id, phase: phase, at: point, landing: landing, isSplit: mirror != nil,
            time: now, radius: radius
        )
        for step in steps {
            switch step {
            case .begin(let p):
                bridge = classify(p)
                backspaceSince = bridge == .backspace ? now : nil
                if bridge == .none {
                    engine.touchBegan(at: p)
                    engine.touchMoved(to: p)
                }
            case .move(let p):
                if bridge == .none { engine.touchMoved(to: p) }
            case .finish(let p):
                switch bridge {
                case .none:
                    let result = engine.touchEnded(at: p)
                    if case .specialSwipe(let special) = result {
                        if special == .keyboardBackspace, !text.isEmpty { text.removeLast() }
                        if special == .keyboardSpace { text += " " }
                    } else if case .none = result {
                        break
                    } else {
                        text += typed(result)
                    }
                case .backspace:
                    // A hold already deleted as it repeated; lifting adds nothing.
                    let repeats = repeatedDeletes(heldFor: now - (backspaceSince ?? now))
                    deleteLast(repeats > 0 ? repeats : 1)
                case .enter:
                    text += "\n"
                case .space:
                    text += " "
                default:
                    break
                }
                bridge = .none
            case .abandon:
                if bridge == .backspace {
                    deleteLast(repeatedDeletes(heldFor: now - (backspaceSince ?? now)))
                }
                engine.touchCancelled()
                bridge = .none
            }
        }
    }

    func down(_ id: Int, _ p: CGPoint, radius: CGFloat = 12, after: TimeInterval? = nil) {
        touch(id, .began, p, radius: radius, after: after)
    }
    func up(_ id: Int, _ p: CGPoint, radius: CGFloat = 12, after: TimeInterval? = nil) {
        touch(id, .ended, p, radius: radius, after: after)
    }

    func tap(_ id: Int, _ key: GridPosition, onMirror: Bool) {
        let c = keyCentre(key, onMirror: onMirror)
        down(id, c)
        up(id, c)
    }

    /// Points every 4pt along a stroke whose heading turns evenly from
    /// `degrees - curl` to `degrees + curl` (0 = right, counter-clockwise).
    func path(from start: CGPoint, degrees: Double, length: CGFloat, curl: Double = 0) -> [CGPoint] {
        var points: [CGPoint] = []
        var p = start
        var travelled: CGFloat = 0
        while travelled < length {
            let step = min(4, length - travelled)
            let progress = Double((travelled + step / 2) / max(length, 1))
            let heading = (degrees - curl + 2 * curl * progress) * .pi / 180
            p = CGPoint(x: p.x + CGFloat(cos(heading)) * step, y: p.y - CGFloat(sin(heading)) * step)
            points.append(p)
            travelled += step
        }
        return points
    }

    func swipe(
        _ id: Int, _ key: GridPosition, degrees: Double, length: CGFloat,
        offset: CGPoint = .zero, curl: Double = 0, onMirror: Bool
    ) {
        let c = keyCentre(key, onMirror: onMirror)
        let start = CGPoint(x: c.x + offset.x, y: c.y + offset.y)
        let points = path(from: start, degrees: degrees, length: length, curl: curl)
        down(id, start)
        for p in points.dropLast() { touch(id, .moved, p) }
        up(id, points.last ?? start)
    }
}

let aKey = GridPosition(row: 0, col: 0)
let nKey = GridPosition(row: 0, col: 1)

do {
    typealias Zone = TouchLanding.Zone
    func decide(_ split: Bool, _ a: Zone, _ aMirror: Bool, _ b: Zone, _ bMirror: Bool) -> String {
        "\(TouchRollover.decide(isSplit: split, earlier: TouchLanding(zone: a, onMirror: aMirror), new: TouchLanding(zone: b, onMirror: bMirror)))"
    }
    expect("split: edge contact while a key is held on the same half is ignored", decide(true, .typing, true, .edgeControl, true), "ignoreNew")
    expect("split: key touch drops an edge contact resting on the same half", decide(true, .edgeControl, false, .typing, false), "dropEarlier")
    expect("split: backspace on one half rolls over to a key on the other", decide(true, .edgeControl, true, .typing, false), "commitEarlier")
    expect("split: key on one half rolls over to backspace on the other", decide(true, .typing, false, .edgeControl, true), "commitEarlier")
    expect("split: two keys on one half still roll over", decide(true, .typing, false, .typing, false), "commitEarlier")
    expect("single keyboard: key rolls over to backspace", decide(false, .typing, false, .edgeControl, false), "commitEarlier")
    expect("single keyboard: backspace rolls over to a key", decide(false, .edgeControl, false, .typing, false), "commitEarlier")
    expect(
        "split: a key touch while backspace is being swiped is the base of the thumb",
        "\(TouchRollover.decide(isSplit: true, earlier: TouchLanding(zone: .edgeControl, onMirror: true), new: TouchLanding(zone: .typing, onMirror: true), earlierTravel: 30))",
        "ignoreNew"
    )
}

print("swiping backspace while the base of the thumb drags over s")
do {
    // Build 103: a swipe left on the split half's backspace typed ">" and "S".
    // The thumb tip swipes left on the rail; 40ms in, the base of the thumb
    // lands on "s" beside it and drags along. The swipe must stay a backspace
    // swipe, with the second contact ignored from touchdown to lift.
    var sequencer = TouchSequencer<Int>()
    let edge = TouchLanding(zone: .edgeControl, onMirror: true)
    let key = TouchLanding(zone: .typing, onMirror: true)
    var steps: [String] = []
    func run(_ id: Int, _ phase: TouchSequencer<Int>.Phase, _ x: CGFloat, _ landing: TouchLanding) {
        for step in sequencer.handle(id, phase: phase, at: CGPoint(x: x, y: 200), landing: landing, isSplit: true) {
            switch step {
            case .begin: steps.append("begin\(id)")
            case .move: break
            case .finish: steps.append("finish\(id)")
            case .abandon: steps.append("abandon")
            }
        }
    }
    run(1, .began, 700, edge)
    run(1, .moved, 690, edge)
    run(1, .moved, 675, edge)
    run(2, .began, 640, key)
    run(1, .moved, 650, edge)
    run(2, .moved, 620, key)
    run(1, .moved, 620, edge)
    run(2, .ended, 600, key)
    run(1, .ended, 600, edge)
    expect("the backspace swipe is finished and the thumb base types nothing", steps.joined(separator: " "), "begin1 finish1")

    // A hand resting still on the rail still gives way to the thumb typing.
    sequencer = TouchSequencer<Int>()
    steps = []
    run(1, .began, 700, edge)
    run(1, .moved, 702, edge)
    run(2, .began, 640, key)
    run(2, .ended, 640, key)
    run(1, .ended, 702, edge)
    expect("a still contact on the rail is dropped for the key", steps.joined(separator: " "), "begin1 abandon begin2 finish2")
}

let splitConfigs: [(name: String, width: CGFloat, mode: SplitKeyboardMode)] = [
    ("unfolded upright 669pt", 669, .always),
    ("wide 1000pt", 1000, .wideScreens),
    ("squeezed phone 393pt", 393, .always),
]

for config in splitConfigs {
    for railOnRight in [true, false] {
        for onMirror in [false, true] {
            // The left half is the primary; both halves' rails on the same side.
            let side = onMirror ? "right" : "left"
            let name = "\(config.name), rails \(railOnRight ? "right" : "left"), \(side) half"
            func sim() -> SplitSim { SplitSim(width: config.width, railOnRight: railOnRight, mode: config.mode) }

            // The palm cases are for a rail under the hand, on the half's
            // outer side, where "original" was reported (the right half,
            // rail right). A rail on the inner side is the far end of the
            // thumb's reach: nothing rests there, and a contact on it is the
            // thumb tip (see the flat-thumb tests below).
            if railOnRight == onMirror {
                // The reported bug: "original" on one half. Reaching for "a" brings
                // the base of the thumb down on the rail; it is still there when
                // the thumb lands on "n" for "l", and it touches again as the
                // thumb curls down. Read as rollovers that typed "in".
                do {
                    let k = sim()
                    let palm = k.railPoint(onMirror: onMirror)
                    k.tap(1, iKey, onMirror: onMirror)
                    k.tap(2, nKey, onMirror: onMirror)
                    let a = k.keyCentre(aKey, onMirror: onMirror)
                    k.down(3, a)
                    k.down(4, palm)
                    k.up(3, a)
                    let n = k.keyCentre(nKey, onMirror: onMirror)
                    let lStroke = k.path(from: n, degrees: 270, length: k.half)
                    k.down(5, n)
                    k.up(4, palm)
                    k.touch(5, .moved, lStroke[0])
                    k.touch(5, .moved, lStroke[1])
                    k.down(6, palm)
                    for p in lStroke.dropFirst(2).dropLast() { k.touch(5, .moved, p) }
                    k.up(5, lStroke[lStroke.count - 1])
                    k.up(6, palm)
                    expect("\(name): \"inal\" with the palm brushing the rail", k.text, "inal")
                }

                // The palm lands first, then the thumb: nothing typed is deleted.
                do {
                    let k = sim()
                    let palm = k.railPoint(onMirror: onMirror)
                    k.tap(1, iKey, onMirror: onMirror)
                    k.tap(2, nKey, onMirror: onMirror)
                    k.down(3, palm)
                    let a = k.keyCentre(aKey, onMirror: onMirror)
                    k.down(4, a)
                    k.up(4, a)
                    k.up(3, palm)
                    k.swipe(5, nKey, degrees: 270, length: k.half, onMirror: onMirror)
                    expect("\(name): palm down before the thumb deletes nothing", k.text, "inal")
                }

                // The palm lands in the return corner instead of on the rail.
                do {
                    let k = sim()
                    let railX = onMirror ? k.mirror!.railX : k.primaryRailX
                    let corner = CGPoint(x: railX + k.rail / 2, y: k.gridHeight + 30)
                    let a = k.keyCentre(aKey, onMirror: onMirror)
                    k.down(1, a)
                    k.down(2, corner)
                    k.up(1, a)
                    k.up(2, corner)
                    expect("\(name): palm on the return corner adds no newline", k.text, "a")
                }
            }

            // Backspace and return still work on their own.
            do {
                let k = sim()
                k.tap(1, aKey, onMirror: onMirror)
                k.tap(2, nKey, onMirror: onMirror)
                let railSpot = k.railPoint(onMirror: onMirror)
                k.down(3, railSpot)
                k.up(3, railSpot)
                expect("\(name): a rail tap on its own deletes one letter", k.text, "a")
            }

            // Two thumbs: backspace held on this half, a key on the other.
            do {
                let k = sim()
                k.tap(1, aKey, onMirror: onMirror)
                k.tap(2, nKey, onMirror: onMirror)
                let railSpot = k.railPoint(onMirror: onMirror)
                let other = k.keyCentre(iKey, onMirror: !onMirror)
                k.down(3, railSpot)
                k.down(4, other)
                k.up(3, railSpot)
                k.up(4, other)
                expect("\(name): backspace rolls over to the other half's key", k.text, "ai")
            }
        }
    }
}

do {
    // One keyboard is typed with both thumbs, so the same contacts are a
    // real rollover there: the letter, then the backspace.
    let k = SplitSim(width: 393, railOnRight: true, mode: .off)
    k.tap(1, nKey, onMirror: false)
    let a = k.keyCentre(aKey, onMirror: false)
    let railSpot = k.railPoint(onMirror: false)
    k.down(2, a)
    k.down(3, railSpot)
    k.up(2, a)
    k.up(3, railSpot)
    expect("single keyboard: key then backspace rollover still deletes", k.text, "n")
}

print("\nSplit keyboard: every key and direction types the same on both halves")
for config in splitConfigs {
    for railOnRight in [true, false] {
        let name = "\(config.name), rail \(railOnRight ? "right" : "left")"
        func run(onMirror: Bool, _ body: (SplitSim) -> Void) -> String {
            let k = SplitSim(width: config.width, railOnRight: railOnRight, mode: config.mode)
            k.text = "#"
            body(k)
            return k.text
        }
        let probe = SplitSim(width: config.width, railOnRight: railOnRight, mode: config.mode)
        let hs = probe.half
        let kw = probe.kw
        let touchdowns: [CGPoint] = [
            .zero,
            CGPoint(x: -kw * 0.3, y: -keyHeight * 0.3), CGPoint(x: kw * 0.3, y: -keyHeight * 0.3),
            CGPoint(x: -kw * 0.3, y: keyHeight * 0.3), CGPoint(x: kw * 0.3, y: keyHeight * 0.3),
        ]

        var differs: [String] = []
        var lost: [String] = []
        var strokes = 0
        for row in 0..<3 {
            for col in 0..<3 {
                let key = GridPosition(row: row, col: col)
                for degrees in stride(from: 0.0, to: 360, by: 15) {
                    for length in [4, hs * 0.65, hs, hs * 1.5] {
                        for curl in [0.0, -20, 20] {
                            for offset in touchdowns {
                                let strokeOn: (Bool) -> String = { onMirror in
                                    run(onMirror: onMirror) {
                                        $0.swipe(1, key, degrees: degrees, length: length, offset: offset, curl: curl, onMirror: onMirror)
                                    }
                                }
                                let primary = strokeOn(false)
                                let mirrored = strokeOn(true)
                                strokes += 1
                                let label = "r\(row)c\(col) \(Int(degrees))° \(Int(length))pt curl \(Int(curl)) from (\(Int(offset.x)),\(Int(offset.y)))"
                                if primary != mirrored { differs.append("\(label): \(primary) vs \(mirrored)") }
                                // Every stroke that starts on a key types exactly one
                                // character and never removes one.
                                if !primary.hasPrefix("#") || primary.count != 2 { lost.append("\(label): \"\(primary)\"") }
                            }
                        }
                    }
                }
            }
        }
        expect("\(name): \(strokes) strokes type the same on both halves", differs.prefix(5).joined(separator: "; "), "")
        expect("\(name): every stroke types one character, none deletes", lost.prefix(5).joined(separator: "; "), "")

        // Each labeled letter, swiped straight and with the curl a thumb
        // gives it either way, on both halves.
        var wrong: [String] = []
        let letters = KeyboardLayoutData.letterGrid
        for row in 0..<3 {
            for col in 0..<3 {
                let key = GridPosition(row: row, col: col)
                for onMirror in [false, true] {
                    let tapped = run(onMirror: onMirror) { $0.tap(1, key, onMirror: onMirror) }
                    if tapped != "#" + letters[row][col].tap { wrong.append("tap \(letters[row][col].tap) on \(onMirror ? "mirror" : "primary"): \(tapped)") }
                    for (direction, char) in letters[row][col].swipes {
                        for curl in [0.0, -20, 20] {
                            // At least 22pt: narrow keys still need a real flick.
                            for length in [max(hs * 0.65, 22), hs, hs * 1.5] {
                                let got = run(onMirror: onMirror) {
                                    $0.swipe(1, key, degrees: direction.angle * 180 / .pi, length: length, curl: curl, onMirror: onMirror)
                                }
                                if got != "#" + char {
                                    wrong.append("\(char) curl \(Int(curl)) \(Int(length))pt on \(onMirror ? "mirror" : "primary"): \(got)")
                                }
                            }
                        }
                    }
                }
            }
        }
        expect("\(name): every letter types itself on both halves", wrong.prefix(5).joined(separator: "; "), "")

        // Touchdowns across the whole mirror half land on the same part of
        // the primary half: grid on grid, rail on rail.
        if let mirror = probe.mirror {
            var misplaced: [String] = []
            var x = mirror.minX
            while x <= mirror.maxX {
                let mapped = x + mirror.offset(forX: x)
                let onMirrorGrid = x >= mirror.gridX && x <= mirror.gridX + probe.gridWidth
                let onMirrorRail = x >= mirror.railX && x <= mirror.railX + probe.rail
                if onMirrorGrid, abs((mapped - probe.primaryGridX) - (x - mirror.gridX)) > 0.001 {
                    misplaced.append("grid x \(x) -> \(mapped)")
                }
                if onMirrorRail, abs((mapped - probe.primaryRailX) - (x - mirror.railX)) > 0.001 {
                    misplaced.append("rail x \(x) -> \(mapped)")
                }
                x += 0.5
            }
            expect("\(name): mirror touchdowns map onto the same spot of the primary half", misplaced.prefix(5).joined(separator: "; "), "")
        } else {
            expect("\(name): layout splits", "single", "split")
        }
    }
}

print("\nGesture engine reads left and right the same")
do {
    func bareEngine() -> GestureEngine {
        let engine = GestureEngine()
        var regions: [GridPosition: CGRect] = [:]
        for row in 0..<3 {
            for col in 0..<3 {
                regions[GridPosition(row: row, col: col)] = CGRect(
                    x: CGFloat(col) * keyWidth, y: CGFloat(row) * keyHeight, width: keyWidth, height: keyHeight
                )
            }
        }
        engine.updateKeyRegions(regions)
        return engine
    }
    func flip(_ direction: SwipeDirection) -> SwipeDirection {
        switch direction {
        case .topLeft: return .topRight
        case .topRight: return .topLeft
        case .left: return .right
        case .right: return .left
        case .bottomLeft: return .bottomRight
        case .bottomRight: return .bottomLeft
        case .top, .bottom: return direction
        }
    }
    /// The result, described as seen in a mirror when `flipped`.
    func describe(_ result: GestureResult, flipped: Bool) -> String {
        func k(_ pos: GridPosition) -> String { "r\(pos.row)c\(flipped ? 2 - pos.col : pos.col)" }
        func d(_ direction: SwipeDirection) -> String { "\(flipped ? flip(direction) : direction)" }
        switch result {
        case .tap(let pos): return "tap \(k(pos))"
        case .swipe(let pos, let direction, _): return "swipe \(k(pos)) \(d(direction))"
        case .swipeBack(let pos, let direction, _): return "back \(k(pos)) \(d(direction))"
        case .circle(let pos): return "circle \(k(pos))"
        case .specialSwipe(let special): return "special \(special)"
        case .none: return "none"
        }
    }

    var asymmetric: [String] = []
    var special: [String] = []
    var count = 0
    for row in 0..<3 {
        for col in 0..<3 {
            for degrees in stride(from: 0.0, to: 360, by: 5) {
                for length in [4, halfSide * 0.65, halfSide, halfSide * 1.5, keyHeight * 2] {
                    for offset in [CGPoint.zero, CGPoint(x: -20, y: -18), CGPoint(x: 20, y: 18), CGPoint(x: -20, y: 18)] {
                        let here = stroke(
                            on: GridPosition(row: row, col: col), degrees: degrees, length: length,
                            offset: offset, engine: bareEngine()
                        )
                        let there = stroke(
                            on: GridPosition(row: row, col: 2 - col), degrees: 180 - degrees, length: length,
                            offset: CGPoint(x: -offset.x, y: offset.y), engine: bareEngine()
                        )
                        count += 1
                        let a = describe(here, flipped: false)
                        let b = describe(there, flipped: true)
                        let label = "r\(row)c\(col) \(Int(degrees))° \(Int(length))pt from (\(Int(offset.x)),\(Int(offset.y)))"
                        if a != b { asymmetric.append("\(label): \(a) vs \(b)") }
                        // Up to two keys of travel is a letter, never the
                        // three-key space or backspace stroke.
                        if a.hasPrefix("special") || a == "none" { special.append("\(label): \(a)") }
                    }
                }
            }
        }
    }
    expect("\(count) strokes read the same mirrored left to right", asymmetric.prefix(5).joined(separator: "; "), "")
    expect("no stroke of up to two keys is a space or backspace", special.prefix(5).joined(separator: "; "), "")

    // A ring drawn either way round is the key's capital.
    var rings: [String] = []
    for row in 0..<3 {
        for col in 0..<3 {
            for clockwise in [true, false] {
                let engine = bareEngine()
                let centre = CGPoint(x: CGFloat(col) * keyWidth + keyWidth / 2, y: CGFloat(row) * keyHeight + keyHeight / 2)
                let radius: CGFloat = 16
                func ringPoint(_ step: Int) -> CGPoint {
                    let turn = Double(step) / 24 * 2 * .pi * (clockwise ? 1 : -1)
                    // Touch down at the ring's left-most point.
                    return CGPoint(
                        x: centre.x - radius * CGFloat(cos(turn)),
                        y: centre.y - radius * CGFloat(sin(turn))
                    )
                }
                engine.touchBegan(at: ringPoint(0))
                for step in 1..<24 { engine.touchMoved(to: ringPoint(step)) }
                let result = describe(engine.touchEnded(at: ringPoint(24)), flipped: false)
                if result != "circle r\(row)c\(col)" { rings.append("r\(row)c\(col) \(clockwise ? "cw" : "ccw"): \(result)") }
            }
        }
    }
    expect("a ring either way round is a circle on every key", rings.joined(separator: "; "), "")
}

print("space bar swipe up versus up and back")
do {
    // An 85pt-tall space bar under the grid, as at keyboard height 324.
    let bar = CGRect(x: 0, y: 3 * keyHeight, width: 3 * keyWidth, height: 85)
    func play(_ ys: [CGFloat]) -> String {
        let engine = makeEngine()
        engine.updateSpaceBarRegion(bar)
        engine.touchBegan(at: CGPoint(x: bar.midX, y: ys[0]))
        for y in ys.dropFirst().dropLast() { engine.touchMoved(to: CGPoint(x: bar.midX, y: y)) }
        switch engine.touchEnded(at: CGPoint(x: bar.midX, y: ys.last!)) {
        case .specialSwipe(.spaceSwipeUpAndBack): return "up and back"
        case .specialSwipe(.spaceSwipeUp): return "up"
        case .tap: return "tap"
        default: return "other"
        }
    }
    let bottom = bar.maxY - 4, top = bar.minY + 4
    let upInside = Array(stride(from: bottom, through: top, by: -4))
    expect("a swipe from the bar's bottom to its top is a swipe up", play(upInside), "up")
    let upAndBack = Array(stride(from: bar.midY, through: bar.midY - 60, by: -4))
        + Array(stride(from: bar.midY - 56, through: bar.midY, by: 4))
    expect("up out of the bar and back down is up and back", play(upAndBack), "up and back")
    let shortReturn = upInside + [top + 6]
    expect("lift-off jitter after a swipe up is not a return", play(shortReturn), "up")
}

print("a finger is read in the layout it landed in")
do {
    // Wide landscape split keyboard: the canvas starts `reach` left of the
    // input view, so a touch at local x is at x + reach on the canvas. The
    // strips beside the input view, and so the reach, are re-measured on
    // every layout pass. A thumb taps the middle of "s" and doesn't move.
    let s = CGPoint(x: 2.5 * keyWidth, y: 2.5 * keyHeight)
    func play(_ reaches: [CGFloat], frozen: Bool) -> String {
        let engine = makeEngine()
        let local = CGPoint(x: s.x - reaches[0], y: s.y)
        var frames = TouchFrames<Int, CGFloat>()
        func point(_ reach: CGFloat, _ phase: Int) -> CGPoint {
            var used = reach
            if frozen {
                switch phase {
                case 0: used = frames.began(1, in: reach)
                case 2: used = frames.ended(1) ?? .nan
                default: used = frames.frame(for: 1) ?? .nan
                }
            }
            return CGPoint(x: local.x + used, y: local.y)
        }
        engine.touchBegan(at: point(reaches[0], 0))
        for reach in reaches.dropFirst().dropLast() { engine.touchMoved(to: point(reach, 1)) }
        return typed(engine.touchEnded(at: point(reaches.last!, 2)))
    }
    // The strips read 0, then 60pt again, while the finger is down.
    let grew: [CGFloat] = [0, 0, 60, 60, 60]
    // They read 60pt and drop back to 0 before the lift.
    let flapped: [CGFloat] = [0, 60, 60, 0, 0]
    expect("read per sample, a still tap on s typed >", play(grew, frozen: false), ">")
    expect("read per sample, a flapping reading typed S", play(flapped, frozen: false), "S")
    expect("read where it landed, the tap types s", play(grew, frozen: true), "s")
    expect("read where it landed, a flapping reading still types s", play(flapped, frozen: true), "s")

    var frames = TouchFrames<Int, CGFloat>()
    expect("a lift with no landing is not taken up", "\(frames.ended(7) == nil)", "true")
    for touch in 0..<25 { frames.began(touch, in: 0) }
    expect("fingers that never lifted are dropped", "\(frames.frames.count <= TouchFrames<Int, CGFloat>.limit)", "true")
}

print("a reading that keeps flipping stops re-laying out the keyboard")
do {
    var guardrail = ChurnGuard(limit: 4, window: 2)
    var applied = 0
    // A bleed reading flips on every layout pass, 50 times a second.
    for i in 0..<100 where guardrail.allowChange(at: Double(i) * 0.02) { applied += 1 }
    expect("a flapping reading is applied only a few times", "\(applied)", "4")
    expect("the guard holds the value once tripped", "\(guardrail.isTripped)", "true")
    expect("it stays held, even much later", "\(guardrail.allowChange(at: 60))", "false")
    guardrail.reset()
    expect("the next appearance starts afresh", "\(guardrail.allowChange(at: 61))", "true")

    var calm = ChurnGuard(limit: 4, window: 2)
    var calmApplied = 0
    // Rotating the phone now and then is not churn.
    for i in 0..<20 where calm.allowChange(at: Double(i) * 1.5) { calmApplied += 1 }
    expect("occasional changes always go through", "\(calmApplied)", "20")
}

print("\nSplit keyboard: the hand resting on a half's edge deletes nothing (\"model\")")

// Typing "model" on the Duo's open screen, right half, gave "mod": the base
// of the thumb came down on that half's backspace, which since build 94
// sits about 8pt from the screen edge, as the thumb lifted off "l". Since
// build 98 a held backspace repeats, so the resting contact deleted "l" and
// then "e". These run through the keyboard's own edge-column hit test.

let rKey = GridPosition(row: 1, col: 2)

func degrees(_ direction: SwipeDirection) -> Double {
    switch direction {
    case .right: return 0
    case .topRight: return 45
    case .top: return 90
    case .topLeft: return 135
    case .left: return 180
    case .bottomLeft: return 225
    case .bottom: return 270
    case .bottomRight: return 315
    }
}

/// m (r, left), o, d (o, down), e: one thumb on one half.
func typeMode(_ k: SplitSim, onMirror: Bool) {
    k.swipe(1, rKey, degrees: 180, length: k.half, onMirror: onMirror)
    k.tap(2, oKey, onMirror: onMirror)
    k.swipe(3, oKey, degrees: 270, length: k.half, onMirror: onMirror)
    k.tap(4, eKey, onMirror: onMirror)
}

/// "mode", then l (n, down).
func typeModel(_ k: SplitSim, onMirror: Bool) {
    typeMode(k, onMirror: onMirror)
    k.swipe(5, nKey, degrees: 270, length: k.half, onMirror: onMirror)
}

let duoConfigs: [(name: String, width: CGFloat, mode: SplitKeyboardMode, bleed: CGFloat)] = [
    // The iPhone Duo simulator, open sideways: a 951x669pt screen with an
    // 801pt input view, keys 78x72.
    ("Duo open sideways 801pt", 801, .always, 0),
    ("Duo open sideways 801pt, wide-screens split", 801, .wideScreens, 0),
    ("Duo open sideways 801pt + 68pt strips", 801, .always, 68),
    ("Duo open upright 669pt", 669, .always, 0),
    ("wide 1000pt + 68pt strips", 1000, .wideScreens, 68),
]

for config in duoConfigs {
    for railOnRight in [true, false] {
        for onMirror in [true, false] {
            let side = onMirror ? "right" : "left"
            let name = "\(config.name), rails \(railOnRight ? "right" : "left"), \(side) half"
            func sim() -> SplitSim {
                SplitSim(width: config.width, railOnRight: railOnRight, mode: config.mode, bleed: config.bleed)
            }
            guard sim().mirror != nil else {
                expect("\(name): splits", "single", "split")
                continue
            }

            do {
                let k = sim()
                typeModel(k, onMirror: onMirror)
                expect("\(name): \"model\"", k.text, "model")
            }

            // This half's rail is on its inner side, away from the hand: the
            // left half with rails right, the right half with rails left.
            let inner = railOnRight != onMirror
            if inner {
                // The reported bug ("@orche>>RR))" for six backspaces): the
                // thumb lies flat across the grid to reach the rail, so its
                // pad touches the key beside the rail and slides toward it
                // as the tip presses backspace.
                let padKey = GridPosition(row: 1, col: railOnRight ? 2 : 0)
                let toward: Double = railOnRight ? 0 : 180
                func flatThumb(_ k: SplitSim, padFirst: Bool, outAndBack: Bool = false) {
                    typeModel(k, onMirror: onMirror)
                    let tip = k.railPoint(onMirror: onMirror)
                    let c = k.keyCentre(padKey, onMirror: onMirror)
                    let padStart = CGPoint(x: c.x + (railOnRight ? 1 : -1) * k.kw * 0.25, y: c.y)
                    var slide = k.path(from: padStart, degrees: toward, length: k.half)
                    if outAndBack { slide += slide.dropLast().reversed() + [padStart] }
                    if padFirst {
                        k.down(21, padStart, radius: 22)
                        k.touch(21, .moved, slide[0], radius: 22)
                        k.down(20, tip, radius: 15)
                    } else {
                        k.down(20, tip, radius: 15)
                        k.down(21, padStart, radius: 22, after: 0.03)
                        k.touch(21, .moved, slide[0], radius: 22)
                    }
                    for p in slide.dropFirst() { k.touch(21, .moved, p, radius: 22) }
                    if padFirst {
                        k.up(20, tip, radius: 15)
                        k.up(21, slide.last!, radius: 22)
                    } else {
                        k.up(21, slide.last!, radius: 22)
                        k.up(20, tip, radius: 15)
                    }
                }
                func outcome(_ k: SplitSim) -> String {
                    k.text == "mode" ? "deleted" : "typed \"\(k.text.dropFirst(5))\" deleting \(max(5 - k.text.count, 0))"
                }
                // What build 111 did with it: backspace thrown away, the
                // pad's slide typed.
                let junk = railOnRight ? ")" : "("
                do {
                    let k = sim()
                    k.knowsInnerRails = false
                    flatThumb(k, padFirst: false)
                    expect("\(name): build 111, flat thumb on backspace, tip first", outcome(k), "typed \"\(junk)\" deleting 0")
                }
                do {
                    let k = sim()
                    k.knowsInnerRails = false
                    flatThumb(k, padFirst: true)
                    expect("\(name): build 111, flat thumb on backspace, pad first", outcome(k), "typed \"\(junk)\" deleting 0")
                }
                for padFirst in [false, true] {
                    for outAndBack in [false, true] {
                        let k = sim()
                        flatThumb(k, padFirst: padFirst, outAndBack: outAndBack)
                        expect(
                            "\(name): flat thumb on backspace, \(padFirst ? "pad" : "tip") first\(outAndBack ? ", pad slides out and back" : "")",
                            outcome(k), "deleted"
                        )
                    }
                }
                // A key held on purpose, then backspace from another finger,
                // is still two fingers: the key types, backspace deletes it.
                do {
                    let k = sim()
                    typeModel(k, onMirror: onMirror)
                    let c = k.keyCentre(padKey, onMirror: onMirror)
                    let tip = k.railPoint(onMirror: onMirror)
                    k.down(21, c)
                    k.down(20, tip, radius: 15, after: 0.4)
                    k.up(20, tip, radius: 15)
                    k.up(21, c)
                    expect("\(name): a key held 0.4s, then backspace", k.text, "model")
                }
                // The hand can't rest on an inner rail: the cases below are
                // for a rail under the hand.
                continue
            }

            // The reported bug: the thumb's base lands on backspace 30ms after
            // "l" lifts and rests there.
            do {
                let k = sim()
                typeModel(k, onMirror: onMirror)
                let palm = k.railPoint(onMirror: onMirror)
                k.down(9, palm, radius: 20, after: 0.03)
                k.touch(9, .moved, palm, radius: 20, after: 0.3)
                k.up(9, palm, radius: 20, after: 0.3)
                expect("\(name): palm resting on backspace as \"l\" lifts", k.text, "model")
            }

            // It lands during the "l" stroke and stays after the lift.
            do {
                let k = sim()
                typeMode(k, onMirror: onMirror)
                let n = k.keyCentre(nKey, onMirror: onMirror)
                let palm = k.railPoint(onMirror: onMirror)
                let stroke = k.path(from: n, degrees: 270, length: k.half)
                k.down(10, n)
                k.touch(10, .moved, stroke[0])
                k.down(11, palm, radius: 20)
                for p in stroke.dropFirst() { k.touch(10, .moved, p) }
                k.up(10, stroke.last!)
                k.up(11, palm, radius: 20, after: 0.6)
                expect("\(name): palm down through \"l\" and after", k.text, "model")
            }

            // On the return key instead.
            do {
                let k = sim()
                typeModel(k, onMirror: onMirror)
                let palm = k.returnPoint(onMirror: onMirror)
                k.down(9, palm, radius: 20, after: 0.05)
                k.up(9, palm, radius: 20, after: 0.6)
                expect("\(name): palm on return as \"l\" lifts", k.text, "model")
            }

            // Late, but palm-sized.
            do {
                let k = sim()
                typeModel(k, onMirror: onMirror)
                let palm = k.railPoint(onMirror: onMirror)
                k.down(9, palm, radius: 60, after: 0.5)
                k.up(9, palm, radius: 60, after: 0.7)
                expect("\(name): a palm-sized contact on backspace", k.text, "model")
            }

            // Late and small as it lands, spreading as the hand settles.
            do {
                let k = sim()
                typeModel(k, onMirror: onMirror)
                let palm = k.railPoint(onMirror: onMirror)
                k.down(9, palm, radius: 25, after: 0.4)
                k.touch(9, .moved, palm, radius: 60, after: 0.1)
                k.up(9, palm, radius: 60, after: 0.6)
                expect("\(name): a contact spreading to palm size", k.text, "model")
            }

            // The thumb's own backspace, return and hold still work.
            do {
                let k = sim()
                typeModel(k, onMirror: onMirror)
                let rail = k.railPoint(onMirror: onMirror)
                k.down(9, rail, radius: 15, after: 0.3)
                k.up(9, rail, radius: 15, after: 0.1)
                expect("\(name): backspace tapped after \"l\"", k.text, "mode")
            }
            do {
                let k = sim()
                typeModel(k, onMirror: onMirror)
                let rail = k.railPoint(onMirror: onMirror)
                k.down(9, rail, radius: 15, after: 0.3)
                k.up(9, rail, radius: 15, after: 0.6)
                expect("\(name): backspace held 0.6s repeats", k.text, "mod")
            }
            do {
                let k = sim()
                typeModel(k, onMirror: onMirror)
                let corner = k.returnPoint(onMirror: onMirror)
                k.down(9, corner, radius: 15, after: 0.3)
                k.up(9, corner, radius: 15, after: 0.1)
                expect("\(name): return tapped after \"l\"", k.text, "model\n")
            }

            // The other thumb's backspace right after "l" is two thumbs.
            do {
                let k = sim()
                typeModel(k, onMirror: onMirror)
                let otherRail = k.railPoint(onMirror: !onMirror)
                k.down(9, otherRail, radius: 15, after: 0.05)
                k.up(9, otherRail, radius: 15, after: 0.1)
                expect("\(name): the other half's backspace right after \"l\"", k.text, "mode")
            }

            // Sweep: every letter tap and labeled swipe on this half, then the
            // hand landing on the rail (top, middle, bottom) or return, 0 to
            // 150ms after the lift, resting briefly or long.
            var strokes: [(label: String, key: GridPosition, direction: SwipeDirection?)] = []
            for row in 0..<3 {
                for col in 0..<3 {
                    let key = GridPosition(row: row, col: col)
                    let keyConfig = KeyboardLayoutData.letterGrid[row][col]
                    strokes.append((keyConfig.tap, key, nil))
                    for (direction, char) in keyConfig.swipes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                        strokes.append((char, key, direction))
                    }
                }
            }
            var misses: [String] = []
            var cases = 0
            for stroke in strokes {
                func type(_ k: SplitSim) {
                    if let direction = stroke.direction {
                        k.swipe(1, stroke.key, degrees: degrees(direction), length: k.half, onMirror: onMirror)
                    } else {
                        k.tap(1, stroke.key, onMirror: onMirror)
                    }
                }
                let solo = sim()
                type(solo)
                if solo.text.isEmpty { misses.append("\(stroke.label) alone typed nothing") }
                let probe = sim()
                let railX = probe.railPoint(onMirror: onMirror).x
                let spots = [
                    CGPoint(x: railX, y: 6),
                    probe.railPoint(onMirror: onMirror),
                    CGPoint(x: railX, y: probe.gridHeight - 6),
                    probe.returnPoint(onMirror: onMirror),
                ]
                for delay in [0.0, 0.05, 0.15] {
                    for spot in spots {
                        for rest in [0.1, 0.6] {
                            cases += 1
                            let k = sim()
                            type(k)
                            k.down(9, spot, radius: 20, after: delay)
                            k.up(9, spot, radius: 20, after: rest)
                            if k.text != solo.text {
                                misses.append("\(stroke.label) + hand at (\(Int(spot.x)),\(Int(spot.y))) \(Int(delay * 1000))ms after, \(rest)s: \"\(k.text)\"")
                            }
                        }
                    }
                }
            }
            expect("\(name): \(strokes.count) letters x \(cases / strokes.count) resting-hand contacts", misses.prefix(5).joined(separator: "; "), "")
        }
    }
}

print("\nSplit keyboard: a rail on a half's inner side is pressed by the thumb tip")

do {
    let key = TouchLanding(zone: .typing, onMirror: false)
    let innerRail = TouchLanding(zone: .edgeControl, onMirror: false, edgeOnInnerSide: true)
    let outerRail = TouchLanding(zone: .edgeControl, onMirror: false)
    func decide(_ a: TouchLanding, _ b: TouchLanding, age: TimeInterval, travel: CGFloat = 0) -> String {
        "\(TouchRollover.decide(isSplit: true, earlier: a, new: b, earlierTravel: travel, sinceEarlierLanded: age))"
    }
    expect("inner rail pressed just after its neighbour key: the key was the pad", decide(key, innerRail, age: 0.05), "dropEarlier")
    expect("inner rail pressed while a key has been held: two fingers", decide(key, innerRail, age: 0.6), "commitEarlier")
    expect("key touched while the inner rail is pressed: the pad", decide(innerRail, key, age: 0.05), "ignoreNew")
    expect("outer rail touched while a key is held: still the hand", decide(key, outerRail, age: 0.05), "ignoreNew")
    expect("key touched while the hand rests on the outer rail: still the thumb", decide(outerRail, key, age: 0.05), "dropEarlier")
    expect("a big contact on an inner rail is a flat thumb, not a palm",
           "\(TouchRollover.isPalm(isSplit: true, landing: TouchLanding(zone: .edgeControl, onMirror: false, radius: 60, edgeOnInnerSide: true), sinceTypingLift: 0.05))", "false")
    expect("a big contact on an outer rail is still a palm",
           "\(TouchRollover.isPalm(isSplit: true, landing: TouchLanding(zone: .edgeControl, onMirror: false, radius: 60), sinceTypingLift: nil))", "true")
}

// MARK: Layout drift

print("\nKeys drawn away from their touch targets are read where they are drawn")

do {
    let expected = CGRect(x: 100, y: 0, width: 238, height: 220)
    func check(_ drawn: CGRect?) -> String {
        LayoutDrift.check(expected: expected, drawn: drawn).map { _ in "drift" } ?? "none"
    }
    expect("grid drawn where touches expect it", check(expected), "none")
    expect("a point of rounding is not drift", check(expected.offsetBy(dx: 1, dy: -1)), "none")
    expect("grid drawn 68pt to the left", check(expected.offsetBy(dx: -68, dy: 0)), "drift")
    expect("grid drawn shorter", check(CGRect(x: 100, y: 0, width: 238, height: 190)), "drift")
    expect("no drawn frame to go by", check(nil), "none")
    expect("a frame a third the size is not the keys", check(CGRect(x: 100, y: 0, width: 80, height: 70)), "none")

    // The strips were read as 68pt for drawing and 0 for the touch: the
    // finger on the drawn backspace rail must not be read on the last column.
    let slid = LayoutDrift.check(expected: expected, drawn: expected.offsetBy(dx: -68, dy: 0))!
    let onDrawnRail = CGPoint(x: expected.maxX - 68 + 30, y: 110)
    expect("uncorrected, a finger on the drawn rail reads as a key", expected.contains(onDrawnRail) ? "key" : "rail", "key")
    expect("corrected, it reads as the rail", expected.contains(slid.corrected(onDrawnRail)) ? "key" : "rail", "rail")

    // Drawn squeezed into 190pt while touches expect 220pt: the bottom row
    // of the drawn grid is still the bottom row.
    let squeezed = LayoutDrift.check(expected: expected, drawn: CGRect(x: 100, y: 0, width: 238, height: 190))!
    let drawnBottomRow = CGPoint(x: 150, y: 190 - 20)
    let row = Int(squeezed.corrected(drawnBottomRow).y / (220 / 3))
    expect("a squeezed grid's bottom row stays the bottom row", "\(row)", "2")

    let left = CGRect(x: 0, y: 0, width: 238, height: 220)
    let right = CGRect(x: 500, y: 0, width: 238, height: 220)
    expect("a finger on the left half's rail belongs to the left half",
           LayoutDrift.isNearer(290, to: left, than: right) ? "left" : "right", "left")
    expect("a finger on the right half belongs to the right half",
           LayoutDrift.isNearer(520, to: left, than: right) ? "left" : "right", "right")
}

print("\nGlitch recorder keeps no touches, keys or characters")

do {
    var log = GlitchLog()
    expect("an ordinary keystroke saves nothing", "\(log.typed(at: 1.1, header: "h"))", "false")
    log.suspect("Two contacts on one half", kind: "two contacts", at: 2)
    expect("a character typed under suspicion is saved", "\(log.typed(at: 2.2, header: "h"))", "true")
    expect("the glitch is the one sentence about that touch",
           log.glitches.last ?? "", "Two contacts on one half; it typed a character\n  h")
    log.suspect("Two contacts on one half", kind: "two contacts", at: 10)
    log.deleted()
    expect("backspace going through clears the suspicion", "\(log.typed(at: 10.2, header: "h"))", "false")
    log.suspect("Two contacts on one half", kind: "two contacts", at: 20)
    expect("a suspicion goes stale", "\(log.typed(at: 22, header: "h"))", "false")
    for i in 0..<50 { log.save("glitch \(i)", kind: "kind \(i)", at: 40 + Double(i) * 10, header: "h") }
    expect("only the last glitches are kept", "\(log.glitches.count)", "\(GlitchLog.glitchLimit)")
    // The app's Clear empties the store while the keyboard still holds its
    // old copy: the next save starts from the store, not from that copy.
    expect("a save after Clear stores only the new glitch", "\(GlitchLog.appending("new", to: []))", "[\"new\"]")
    expect("a full store drops its oldest",
           "\(GlitchLog.appending("new", to: (0..<GlitchLog.glitchLimit).map(String.init)).first ?? "")", "1")
    expect("the same kind of glitch is not saved twice in a moment",
           "\(log.save("again", kind: "kind 49", at: 531, header: "h"))", "false")
}

print("\nA finger is read against the keyboard it was aimed at")

do {
    // "A" is the keyboard as drawn; "B" is what iOS briefly makes of it.
    var history = AimHistory<String>()
    history.observe("A", at: 0)
    expect("nothing changed: the keyboard as it is", history.aimed(live: "A", at: 5), "A")
    // The view changes as the finger comes down, before anything noticed.
    expect("changed this instant: the keyboard from before", history.aimed(live: "B", at: 5.01), "A")
    expect("60ms after the change: still the one from before", history.aimed(live: "B", at: 5.07), "A")
    expect("it changed back: the same keyboard", history.aimed(live: "A", at: 5.1), "A")
    expect("and stays that", history.aimed(live: "A", at: 5.5), "A")

    // A change that stays (rotation, a resize) is the keyboard once a thumb
    // has had time to see it.
    history.observe("C", at: 10)
    expect("100ms into a lasting change: the old keyboard", history.aimed(live: "C", at: 10.1), "A")
    expect("200ms in: the new one", history.aimed(live: "C", at: 10.2), "C")

    // Two quick changes: the last one that was really on screen wins.
    history.observe("D", at: 20)
    history.observe("E", at: 20.05)
    expect("after two quick changes: the last settled keyboard", history.aimed(live: "E", at: 20.1), "C")

    var fresh = AimHistory<String>()
    expect("the first touch ever: the keyboard as it is", fresh.aimed(live: "A", at: 1), "A")
}

print("\nRepeated glitches are spaced out in the report")

do {
    var spaced = GlitchLog()
    let first = spaced.save("corrections", kind: "corrections", at: 10, header: "", every: 120)
    let soon = spaced.save("corrections", kind: "corrections", at: 70, header: "", every: 120)
    let later = spaced.save("corrections", kind: "corrections", at: 131, header: "", every: 120)
    expect("corrections are saved at most every two minutes", "\([first, soon, later])", "[true, false, true]")
}

// MARK: Editable diamonds

do {
    // A layout saved before the diamonds were editable keeps its key edits
    // and gets the default diamonds.
    var old = EditableKeyboardLayout.default
    old.letterGrid[0][0].setValue("w", at: .right)
    var json = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as! [String: Any]
    json.removeValue(forKey: "diamonds")
    let legacy = try? JSONDecoder().decode(EditableKeyboardLayout.self, from: JSONSerialization.data(withJSONObject: json))
    expect("layout saved without diamonds still decodes", legacy?.letterGrid[0][0].value(at: .right) ?? "nil", "w")
    expect("layout saved without diamonds gets default diamonds",
           DiamondSlot.allCases.map { legacy?.diamond($0).title ?? "nil" }.joined(separator: ","),
           "Next keyboard,123 / abc,Shift,Dictation")

    var edited = EditableKeyboardLayout.default
    edited.diamonds[.bottomRight] = .character("@")
    edited.diamonds[.topLeft] = .tab
    let roundTrip = try? JSONDecoder().decode(EditableKeyboardLayout.self, from: JSONEncoder().encode(edited))
    expect("edited diamonds survive a save", roundTrip == edited ? "same" : "changed", "same")

    expect("diamond rows match the keyboard's tap rows",
           DiamondSlot.allCases.map { "\($0.commandRow)" }.joined(separator: ","), "0,1,4,3")
    expect("123 diamond reads abc off the letters",
           DiamondAction.toggleLayer.keyConfig(layer: .numbers).displayLabel ?? "", "abc")
    expect("character diamond types its character",
           DiamondAction.character("@").keyConfig(layer: .letters).tap, "@")
}

print("\nA finger whose lift never arrived")

do {
    // The screenshot of ")))))))" on the split numbers: a stroke on "6" whose
    // lift never reached the keyboard stayed open (its trail still drawn).
    // Presses on the outer backspace rail were ignored beside it, and the
    // next key touched typed it. With UIKit's live touches, it is dropped.
    var sequencer = TouchSequencer<Int>()
    let edge = TouchLanding(zone: .edgeControl, onMirror: true)
    let key = TouchLanding(zone: .typing, onMirror: true)
    var steps: [String] = []
    func run(_ id: Int, _ phase: TouchSequencer<Int>.Phase, _ x: CGFloat, _ landing: TouchLanding, _ t: TimeInterval) {
        for step in sequencer.handle(id, phase: phase, at: CGPoint(x: x, y: 100), landing: landing, isSplit: true, time: t) {
            switch step {
            case .begin: steps.append("begin\(id)")
            case .move: break
            case .finish: steps.append("finish\(id)")
            case .abandon: steps.append("abandon")
            }
        }
    }
    run(1, .began, 680, key, 10)
    run(1, .moved, 760, key, 10.1)
    // Lift lost. Without the check, backspace is ignored beside it:
    run(2, .began, 760, edge, 12)
    expect("without the check, backspace is ignored beside a lost finger", steps.joined(separator: " "), "begin1")
    run(2, .ended, 760, edge, 12.1)

    sequencer = TouchSequencer<Int>()
    steps = []
    run(1, .began, 680, key, 10)
    run(1, .moved, 760, key, 10.1)
    let silent = sequencer.dropLostPrimary(live: [2], at: 12)
    expect("a lost finger's gesture is dropped", silent.map { String(format: "%.1f", $0) } ?? "kept", "1.9")
    run(2, .began, 760, edge, 12)
    run(2, .ended, 760, edge, 12.1)
    expect("then backspace is pressed, nothing typed", steps.joined(separator: " "), "begin1 begin2 finish2")

    sequencer = TouchSequencer<Int>()
    run(1, .began, 680, key, 10)
    expect("a finger UIKit still tracks is kept", sequencer.dropLostPrimary(live: [1, 2], at: 10.5) == nil ? "kept" : "dropped", "kept")
    var idle = TouchSequencer<Int>()
    expect("nothing to drop when no gesture is open", idle.dropLostPrimary(live: [], at: 1) == nil ? "none" : "dropped", "none")

    var frames = TouchFrames<Int, CGFloat>()
    frames.began(1, in: 1)
    frames.began(2, in: 2)
    frames.keepOnly([2])
    expect("frames of lost fingers are forgotten", frames.frames.keys.sorted().map(String.init).joined(separator: ","), "2")
}

print("\nThe same character over and over is reported")

do {
    var watch = RunawayWatch()
    var tripped: [String]?
    for i in 0..<4 {
        tripped = watch.typed(at: 100 + Double(i) * 0.4, repeatsLast: i > 0, how: "a swipe") ?? tripped
    }
    expect("four quick repeats trip (\"))))\" on build 126 went unreported)", tripped.map { RunawayWatch.describe($0) } ?? "nil",
           "The same character was typed 4 times in a row, each within 1.5s of the last: 4x a swipe")

    var slow = RunawayWatch()
    var slowTripped = false
    for i in 0..<6 {
        if slow.typed(at: 100 + Double(i) * 2, repeatsLast: i > 0, how: "a tap") != nil { slowTripped = true }
    }
    expect("slow repeats don't trip", "\(slowTripped)", "false")

    var broken = RunawayWatch()
    var brokenTripped = false
    for i in 0..<7 {
        if broken.typed(at: 100 + Double(i) * 0.3, repeatsLast: i % 4 != 0, how: "a tap") != nil { brokenTripped = true }
        if i == 2 { broken.deleted() }
    }
    expect("different characters or a delete break the run", "\(brokenTripped)", "false")
}

print("\nA backspace swipe that lands on the key beside the rail deletes")

do {
    // Build 128's report: 88pt keys, the rail 6pt past the grid's edge at
    // x 264, a thumb landing 33pt short of it and lifting well inside it.
    let edge: CGFloat = 264
    let rightRail: (CGPoint) -> Bool = { $0.x >= edge + 6 && $0.x <= edge + 94 }
    func read(_ xs: [CGFloat], y: CGFloat = 120, dy: CGFloat = 0, railOnRight: Bool = true) -> String {
        let path = xs.enumerated().map { CGPoint(x: $0.element, y: y + dy * CGFloat($0.offset)) }
        let onRail: (CGPoint) -> Bool = railOnRight ? rightRail : { $0.x <= 82 && $0.x >= -6 }
        return "\(RailRunIn.isBackspace(path: path, railOnRight: railOnRight, gridEdgeX: railOnRight ? edge : 88, keyWidth: 88, onRail: onRail))"
    }
    // Backspace: lifted 55-75pt inside the rail (builds 128-130).
    expect("33pt short, lifted 55pt in (build 128)", read([231, 260, 290, 319]), "true")
    expect("rail on the left, mirrored", read([121, 92, 62, 33], railOnRight: false), "true")
    expect("across, then hooked down the rail (build 128's trail)", read([231, 262, 300, 312], dy: 22), "true")
    expect("from mid-key, lifted deep in the rail (build 130's screenshot)", read([222, 250, 280, 310, 339]), "true")
    // ")": lifted 4-28pt inside the rail (build 130's report), which build
    // 132 deleted.
    expect("\")\" from mid-key, lifted just onto the rail, types", read([212, 230, 250, 262, 274]), "false")
    expect("\")\" lifted 21pt in, types", read([220, 240, 260, 275, 285]), "false")
    expect("\")\" lifted 28pt in, types", read([218, 240, 265, 280, 292]), "false")
    expect("a swipe that ends on the key still types", read([220, 240, 255, 262]), "false")
    expect("lifted back on the keys still types", read([231, 260, 280, 250]), "false")
    expect("from the far side of the key still types", read([190, 230, 270, 320]), "false")
}

print("\nTouchdown reported away from the finger")
do {
    // Build 133 on the Duo's inner display (view 801x332, key and rail 88):
    // ten taps on the right half's backspace each arrived as a touchdown 33pt
    // short of the rail, one move 53-101pt further on at the same height,
    // and the lift. Read from the touchdown they typed ")" or deleted a
    // word part. Read from the first move they are taps on backspace.
    let key = TouchLanding(zone: .typing, onMirror: true)
    let edge = TouchLanding(zone: .edgeControl, onMirror: true)
    func play(_ samples: [(x: CGFloat, t: TimeInterval, landing: TouchLanding)]) -> (steps: String, note: String) {
        var sequencer = TouchSequencer<Int>()
        var steps: [String] = []
        var note = "none"
        for (i, s) in samples.enumerated() {
            let phase: TouchSequencer<Int>.Phase = i == 0 ? .began : i == samples.count - 1 ? .ended : .moved
            for step in sequencer.handle(1, phase: phase, at: CGPoint(x: s.x, y: 100), landing: s.landing, isSplit: true, time: s.t, radius: 17) {
                switch step {
                case .begin(let p): steps.append("begin@\(Int(p.x))")
                case .move(let p): steps.append("move@\(Int(p.x))")
                case .finish(let p): steps.append("finish@\(Int(p.x))")
                case .abandon: steps.append("abandon")
                }
            }
            if let n = sequencer.lastNote { note = "\(n)" }
        }
        return (steps.joined(separator: " "), note)
    }
    for reach in [53, 61, 77, 79, 88, 94, 101] as [CGFloat] {
        let got = play([(672, 10, key), (672 + reach, 10.008, edge), (672 + reach, 10.033, edge)])
        let at = Int(672 + reach)
        expect("a tap \(Int(reach) - 33)pt into the rail, touchdown pinned 33pt short, is a press on the rail",
               got.steps, "begin@672 abandon begin@\(at) finish@\(at)")
        expect("and is noted", got.note, "relocated")
    }
    // A late first report (the main thread was busy) still jumps.
    expect("the same tap heard 16ms on is a press on the rail",
           play([(672, 10, key), (740, 10.016, edge), (740, 10.04, edge)]).steps, "begin@672 abandon begin@740 finish@740")
    // Real fingers: fast flicks from the report's other strokes, 6-11
    // samples over 50-120ms.
    expect("a fast flick onto the rail stays a stroke from the key",
           play([(672, 10, key), (684, 10.008, key), (706, 10.016, edge), (730, 10.024, edge), (745, 10.04, edge)]).steps,
           "begin@672 move@684 move@706 move@730 finish@745")
    expect("a flick landing already at 2500pt/s stays a stroke",
           play([(672, 10, key), (692, 10.008, key), (712, 10.016, edge), (712, 10.03, edge)]).steps,
           "begin@672 move@692 move@712 finish@712")
    expect("a 40pt first move after a 60ms stall stays a stroke",
           play([(672, 10, key), (712, 10.06, edge), (712, 10.08, edge)]).steps, "begin@672 move@712 finish@712")
    expect("a far second move is a stroke, not a jump",
           play([(672, 10, key), (674, 10.008, key), (740, 10.016, edge), (740, 10.03, edge)]).steps,
           "begin@672 move@674 move@740 finish@740")
    expect("a tap that only lifts is untouched", play([(672, 10, key), (672, 10.05, key)]).steps, "begin@672 finish@672")
    // The hand guard still applies where the finger really was.
    var sequencer = TouchSequencer<Int>()
    _ = sequencer.handle(1, phase: .began, at: CGPoint(x: 672, y: 100), landing: key, isSplit: true, time: 10, radius: 20)
    let palm = TouchLanding(zone: .edgeControl, onMirror: true, radius: 50)
    let steps = sequencer.handle(1, phase: .moved, at: CGPoint(x: 740, y: 100), landing: palm, isSplit: true, time: 10.008, radius: 50)
    expect("a palm-sized contact that jumps onto the outer rail is dropped", steps == [.abandon] ? "abandon" : "\(steps)", "abandon")
    expect("thresholds", "\(TouchSequencer<Int>.touchdownWasMisplaced(jump: 29, after: 0.008)) \(TouchSequencer<Int>.touchdownWasMisplaced(jump: 33, after: 0.008)) \(TouchSequencer<Int>.touchdownWasMisplaced(jump: 33, after: 0.02))", "false true false")
}

print("\nLines that pin touchdowns")
do {
    var pins = PinnedTouchdowns()
    expect("nothing is pinned to start with", "\(pins.isPinned(CGPoint(x: 686, y: 150)))", "false")
    // A tap on the rail whose touchdown came in at x 686 and jumped 60pt.
    pins.learn(touchdown: CGPoint(x: 686, y: 150), next: CGPoint(x: 746, y: 150.2))
    expect("a jump along x makes a line across, not down", "\(pins.xLines) \(pins.yLines)", "[686.0] []")
    expect("the next touchdown on it is pinned, at any height", "\(pins.isPinned(CGPoint(x: 686.3, y: 40)))", "true")
    expect("one beside it is not", "\(pins.isPinned(CGPoint(x: 684, y: 150)))", "false")
    pins.learn(touchdown: CGPoint(x: 686.2, y: 90), next: CGPoint(x: 730, y: 90))
    expect("the same line is kept once", "\(pins.xLines.count)", "1")
    // A lower key row past a line down the screen.
    pins.learn(touchdown: CGPoint(x: 300, y: 129), next: CGPoint(x: 300.4, y: 210))
    expect("a jump down makes a line down", "\(pins.yLines)", "[129.0]")
    expect("a key on that line is pinned", "\(pins.isPinned(CGPoint(x: 120, y: 129.5)))", "true")
    pins.reset()
    expect("reset forgets them", "\(pins.isEmpty)", "true")

    // A window that fits its screen has no lines; one that reaches past
    // its screen's far edges has those edges.
    pins.noteWindow(origin: CGPoint(x: 33, y: 367), size: CGSize(width: 801, height: 302), screen: CGSize(width: 951, height: 669))
    expect("a window inside its screen adds no line", "\(pins.isEmpty)", "true")
    pins.noteWindow(origin: CGPoint(x: 0, y: 337), size: CGSize(width: 801, height: 332), screen: CGSize(width: 678, height: 466))
    expect("a window past a stale screen is pinned at that screen's edges", "\(pins.xLines) \(pins.yLines)", "[678.0] [129.0]")
    for _ in 0..<3 { pins.noteWindow(origin: .zero, size: CGSize(width: 801, height: 332), screen: CGSize(width: 678, height: 466)) }
    expect("lines never pile up", "\(pins.xLines.count) \(pins.yLines.count)", "1 1")
}

print("\nGlitch entries say which screen the keyboard is on (#149)")
expect("every field", GlitchLog.screenContext(
    sceneScreen: CGSize(width: 678, height: 466), mainScreen: CGSize(width: 951, height: 669),
    orientation: "landscape left", heightCap: 302, sinceAppeared: 4.25
), "scene screen 678x466 main screen 951x669 orientation landscape left height cap 302 shown 4.2s ago")
expect("no window yet, no cap", GlitchLog.screenContext(
    sceneScreen: nil, mainScreen: CGSize(width: 402, height: 874),
    orientation: "unknown", heightCap: nil, sinceAppeared: nil
), "scene screen unknown main screen 402x874 orientation unknown height cap none shown unknown ago")

print("\nAn unsplit rail delete of what was just typed is saved (#135, #149)")
do {
    func run(radius: CGFloat = 41.7, since: TimeInterval? = 0.12, typed: Bool = true, released: Bool = false) -> [String] {
        var log = GlitchLog()
        if typed { log.typed(at: 10, header: "h") }
        log.unsplitRailLanded(radius: radius, sinceKeyLift: since)
        if released { log.unsplitRailReleased() }
        log.deleted(at: 10.2, header: "h")
        return log.glitches
    }
    expect("radius and time since the key, nothing else", run().joined(),
           "Backspace on the unsplit rail deleted a character just typed: contact radius 42pt, 0.12s after a key was let go\n  h")
    expect("long after a key: not saved", "\(run(since: 1.5).count)", "0")
    expect("no key before: not saved", "\(run(since: nil).count)", "0")
    expect("nothing typed to delete: not saved", "\(run(typed: false).count)", "0")
    expect("the finger has gone: not saved", "\(run(released: true).count)", "0")
    var log = GlitchLog()
    for t in [10.0, 30, 80] as [TimeInterval] {
        log.typed(at: t, header: "h")
        log.unsplitRailLanded(radius: 20.8, sinceKeyLift: 0.3)
        log.deleted(at: t + 0.1, header: "h")
    }
    expect("spaced a minute apart", "\(log.glitches.count)", "2")
}

// MARK: The gap between the keys and the rail (#150)

print("\nThe 2pt gap between the keys and the rail belongs to the rail")
do {
    // (screen, input view width, split). Unsplit: an iPhone upright and the
    // Duo folded. Split: the Duo open, upright and sideways.
    let layouts: [(String, CGFloat, SplitKeyboardMode)] = [
        ("iPhone 402pt unsplit", 402, .off),
        ("Duo folded 466pt unsplit", 466, .off),
        ("Duo open 669pt split", 669, .always),
        ("Duo open 801pt split", 801, .always),
    ]
    for (name, width, splitMode) in layouts {
        for railOnRight in [true, false] {
            let k = SplitSim(width: width, railOnRight: railOnRight, mode: splitMode)
            expect("\(name): split", "\(k.mirror != nil)", "\(splitMode == .always)")
            for onMirror in (k.mirror == nil ? [false] : [false, true]) {
                let gridX = onMirror ? k.mirror!.gridX : k.primaryGridX
                let edge = railOnRight ? gridX + k.gridWidth : gridX
                let outward: CGFloat = railOnRight ? 1 : -1
                let side = "\(name), rail \(railOnRight ? "right" : "left"), \(onMirror ? "second half" : "first half")"
                var deleted: [String] = []
                for into in [0.25, 0.5, 1.0, 1.5, 1.75, 2.0] as [CGFloat] {
                    k.text = "ab"
                    let p = CGPoint(x: edge + outward * into, y: k.gridHeight * 0.6)
                    k.down(1, p)
                    k.up(1, p)
                    deleted.append(k.text)
                    k.wait(1)
                }
                expect("\(side): taps across the gap delete", "\(deleted)", "\(Array(repeating: "a", count: 6))")
                k.text = ""
                let inside = CGPoint(x: edge - outward * 0.25, y: k.gridHeight / 2)
                k.down(1, inside)
                k.up(1, inside)
                expect("\(side): a tap just inside the grid still types", "\(k.text.count)", "1")
            }
        }
    }
    // Split halves whose rails are on opposite sides: a touch in the second
    // half's gap must reach the first half's rail, not the space past its
    // other edge.
    for railOnRight in [true, false] {
        let layout = split(width: 801, railOnRight: !railOnRight, rightRailOnRight: railOnRight, mode: .always)!
        let kwide = sizing(.always, width: 801)
        let gridWidth = kwide.keyWidth * 3 + 4
        let column = EdgeControlColumn.make(
            railOnRight: !railOnRight, layoutOriginX: layout.primaryGridX, mainGridWidth: gridWidth,
            spacing: 2, railWidth: kwide.railWidth, top: 0, gridBottom: 220, bottom: 280
        )
        let edge = railOnRight ? layout.gridX + gridWidth : layout.gridX
        let results = ([0.25, 0.75, 1.25, 1.75] as [CGFloat]).map { into -> String in
            let x = edge + (railOnRight ? into : -into)
            return "\(column.control(at: CGPoint(x: x + layout.offset(forX: x), y: 100)) == .backspace)"
        }
        expect("801pt, opposite rails, second rail \(railOnRight ? "right" : "left"): its gap is backspace",
               results.joined(separator: " "), "true true true true")
    }
}

print("\nLaunch diary: a keyboard that never drew says so on its next launch")
do {
    var diary = LaunchDiary.started(pid: 10, at: 1000)
    diary.reach(.willAppear, at: 1000.2)
    diary.reach(.didAppear, at: 1000.4)
    let stored = LaunchDiary(diary.encoded)
    expect("the diary survives being stored", "\(stored == diary)", "true")
    expect("a launch killed before its keys drew is reported by the next process",
           "\(LaunchDiary.unfinished(stored, currentPID: 11)?.contains("appearing (the keys never drew), 0.4s") ?? false)", "true")
    expect("the same process never reports itself", "\(LaunchDiary.unfinished(stored, currentPID: 10) == nil)", "true")
    diary.reach(.drawn, at: 1000.5)
    expect("a launch that drew its keys is not reported", "\(LaunchDiary.unfinished(diary, currentPID: 11) == nil)", "true")
    expect("a quick first draw is not slow", "\(diary.slowFirstDraw() == nil)", "true")
    var slow = LaunchDiary.started(pid: 12, at: 2000)
    slow.reach(.didAppear, at: 2000.3)
    slow.reach(.drawn, at: 2002.5)
    expect("a first draw 2.5s after loading is reported as slow",
           slow.slowFirstDraw() ?? "nil", "The keyboard took 2.5s from loading to drawing its keys (appeared after 0.3s)")
    var putAway = LaunchDiary.started(pid: 13, at: 3000)
    putAway.reach(.left, at: 3000.1)
    expect("a keyboard put away before drawing is not reported", "\(LaunchDiary.unfinished(putAway, currentPID: 14) == nil)", "true")
    expect("nothing stored reads as no diary", "\(LaunchDiary(nil) == nil)", "true")
    expect("a launch never told to appear is reported with its stage",
           "\(LaunchDiary.unfinished(.started(pid: 15, at: 0), currentPID: 16)?.contains("loading its view") ?? false)", "true")
}

print("\nShift, caps lock and autocapitalization (formal/ShiftState.qnt)")

do {
    enum Step: CaseIterable { case tap, type, autoOn, autoOff }
    func run(_ steps: [Step], from start: ShiftLogic = ShiftLogic()) -> ShiftLogic {
        var shift = start
        for step in steps {
            switch step {
            case .tap: shift.toggle()
            case .type: shift.characterInserted()
            case .autoOn: shift.autocapitalize { true }
            case .autoOff: shift.autocapitalize { false }
            }
        }
        return shift
    }
    // Every state reachable in up to five steps, like the model's exploration.
    var reachable: [ShiftLogic] = [ShiftLogic()]
    var frontier: [[Step]] = [[]]
    for _ in 0..<5 {
        frontier = frontier.flatMap { path in Step.allCases.map { path + [$0] } }
        reachable += frontier.map { run($0) }
    }
    expect("caps lock is always shifted",
           "\(reachable.allSatisfy { !$0.isCapsLocked || $0.isShifted })", "true")
    expect("an automatic shift is a shift without caps lock",
           "\(reachable.allSatisfy { !$0.isAutomatic || ($0.isShifted && !$0.isCapsLocked) })", "true")
    expect("one tap dismisses an automatic shift instead of locking caps",
           "\(run([.autoOn, .tap]) == ShiftLogic())", "true")
    expect("two taps from off lock caps", "\(run([.tap, .tap]).isCapsLocked)", "true")
    let locked = run([.tap, .tap, .type])
    expect("typing keeps caps lock", "\(locked.isCapsLocked && locked.isShifted)", "true")
    expect("typing ends a one-shot shift", "\(run([.tap, .type]).isShifted)", "false")
    let manual = run([.tap])
    expect("autocapitalization keeps a manual shift",
           "\(run([.autoOff], from: manual) == manual && run([.autoOn], from: manual) == manual)", "true")
    expect("autocapitalization keeps caps lock", "\(run([.autoOff], from: run([.tap, .tap])).isCapsLocked)", "true")
}

print("\nUndo history is limited")

do {
    var history = EditHistory()
    for i in 0..<(EditHistory.limit + 5) { history.recordInsert("word\(i) ") }
    expect("undo history keeps only the last 50 steps", "\(history.undoStack.count)", "\(EditHistory.limit)")
    expect("the oldest steps are dropped first",
           "\(history.undoStack.first == .inserted("word5 "))", "true")
}

print("\nA custom layout is kept in the shared app-group store")

do {
    // The app saves the layout and the keyboard reads it. Both go through
    // KeyboardState.appGroupSuiteName (stubbed to a test suite here).
    let key = KeyboardLayoutData.customLayoutDefaultsKey
    let suite = UserDefaults(suiteName: KeyboardState.appGroupSuiteName)!
    suite.removeObject(forKey: key)
    var custom = EditableKeyboardLayout.default
    custom.letterGrid[0][0].setValue("w", at: .right)
    KeyboardLayoutData.saveEditableLayout(custom)
    expect("a saved layout is written to the app-group store", "\(suite.data(forKey: key) != nil)", "true")
    expect("the keyboard reads the saved layout back from the app-group store",
           KeyboardLayoutData.savedEditableLayout()?.letterGrid[0][0].value(at: .right) ?? "nil", "w")
    KeyboardLayoutData.restoreDefaultEditableLayout()
    expect("restoring the default layout clears the app-group store", "\(suite.data(forKey: key) == nil)", "true")
}

print("\n\(passes) passed, \(failures) failed")
JUnit.write(suite: "GestureEngine")
exit(failures == 0 ? 0 : 1)
