import CoreGraphics
import Foundation

// MARK: - Gesture Result

enum GestureResult {
    case tap(GridPosition)
    /// `reach` is how far the finger travelled from touchdown, normalized by the
    /// key's half-side: ~0.3 is a wobble off a tap, ~1.0 reaches the key edge.
    /// Callers use it to require extra commitment for unlabeled targets.
    case swipe(fromKey: GridPosition, direction: SwipeDirection, reach: CGFloat)
    case swipeBack(fromKey: GridPosition, direction: SwipeDirection, reach: CGFloat) // uppercase variant
    case circle(GridPosition) // uppercase of tap char
    case specialSwipe(SpecialSwipe)
    case none

    enum SpecialSwipe {
        case spaceSwipeUp          // toggle symbols
        case spaceSwipeUpAndBack   // toggle center labels
        case spaceCursorLeft       // move insertion point left
        case spaceCursorRight      // move insertion point right
        case keyboardSpace         // long horizontal stroke across three keys
        case keyboardBackspace     // long vertical stroke across three keys
        case globeSwipeLeft        // toggle full width
        case globeSwipeRight       // toggle full width
        case globeSwipeUp          // increase size
        case globeSwipeDown        // decrease size
        case globeCircle           // move command bar
        case globeBackAndForth     // swipe out and back: toggle the split keyboard
    }
}

// MARK: - Gesture Engine

class GestureEngine {
    private(set) var points: [CGPoint] = []
    private var keyRegions: [GridPosition: CGRect] = [:]
    private var spaceBarRegion: CGRect = .zero
    private var spaceBarGutterRegion: CGRect = .zero
    private var globeRegion: CGRect = .zero
    private var resizeRegion: CGRect = .zero
    private var forgivingCommandRegions: [GridPosition: CGRect] = [:]

    var hasActiveGesture: Bool { !points.isEmpty }

    /// What the engine hit-tests against right now, for the touch debug overlay.
    var debugKeyRegions: [GridPosition: CGRect] { keyRegions }
    var debugSpaceBarRegion: CGRect { spaceBarRegion }

    /// Directions that carry a visible label on a key. A stroke that lands
    /// just outside a labeled direction's 45° sector, in a neighbouring sector
    /// with nothing drawn in it, is a slightly crooked swipe for the label,
    /// not a request for an invisible target.
    var labeledDirections: (GridPosition) -> Set<SwipeDirection> = { _ in [] }

    /// Directions that type something even though no label is drawn for them,
    /// such as the symbol overlay while its labels are hidden ("?" to the left
    /// of "i"). Users learn these positions, so a labeled neighbour must not
    /// widen into them: a leftward flick on "i" that dips a few degrees below
    /// horizontal is a "?", not the "x" an eighth of a turn further round.
    var hiddenTargetDirections: (GridPosition) -> Set<SwipeDirection> = { _ in [] }
    /// Reach, in key half-sides, a stroke needs before a hidden target can
    /// fire (the keyboard's unlabeled-symbol gate). Shorter strokes cannot type
    /// the hidden symbol anyway, so they keep the labeled neighbour's wider
    /// sector rather than collapsing to the key's own letter.
    var hiddenTargetMinimumReach: () -> CGFloat = { 0 }

    // Thresholds
    private let tapDistanceThreshold: CGFloat = 15.0
    private let minSwipeDistance: CGFloat = 20.0
    /// Floor for how far a stroke must leave touchdown before it can mean a
    /// secondary character rather than the key's own letter. Fast thumb typing
    /// rolls the contact point well past a hairline, so this sits above the
    /// drift a tap produces.
    private let subcellActivationDistance: CGFloat = 18.0
    /// The same commitment expressed in key half-sides, so large keys demand
    /// proportionally more travel. On the default 78x72pt key this is 21.6pt
    /// (was 18.7pt at 0.52, which a thumb rolling off a fast tap could reach).
    /// Short deliberate flicks run ~0.65 half-sides and the unlabeled-symbol
    /// gate sits at 0.80, so both stay above it.
    private let subcellActivationReach: CGFloat = 0.60
    /// How far a stroke that starts on the space bar must travel before it
    /// stops being a space and becomes a cursor move or a symbols toggle.
    /// A thumb pressing the bar from the side rolls its contact point 15-25pt,
    /// past the 15/20pt tap and swipe thresholds used elsewhere, which turned
    /// ordinary space presses into cursor moves or layer toggles. Letter keys
    /// already tolerate ~22pt of drift (see `subcellActivationReach`).
    private let spaceGestureDistance: CGFloat = 30.0
    /// How far a labeled direction's sector reaches, each side of its centre
    /// line, into a neighbouring unlabeled sector. Plain sectors are ±22.5°.
    private let labeledSectorHalfWidth: Double = .pi * 34 / 180
    /// How much the key centre, rather than touchdown, pulls the resolved
    /// direction. Users swipe in a direction; they do not aim at a label's
    /// position. Measuring purely from the centre turned a short rightward
    /// swipe that began left of centre into a left swipe ("c" for "b"),
    /// because its farthest point was still left of centre.
    private let centerAimWeight: CGFloat = 0.35

    // MARK: - Setup

    func updateKeyRegions(_ regions: [GridPosition: CGRect]) {
        self.keyRegions = regions
    }

    func updateSpaceBarRegion(_ region: CGRect, gutterRegion: CGRect = .zero) {
        self.spaceBarRegion = region
        self.spaceBarGutterRegion = gutterRegion
    }

    func updateGlobeRegion(_ region: CGRect) {
        self.globeRegion = region
    }

    func updateResizeRegion(_ region: CGRect) {
        self.resizeRegion = region
    }

    func updateForgivingCommandRegions(_ regions: [GridPosition: CGRect]) {
        forgivingCommandRegions = regions
    }

    func keyPosition(at point: CGPoint) -> GridPosition? {
        keyAt(point)
    }

    // MARK: - Touch Tracking

    func touchBegan(at point: CGPoint) {
        points = [point]
    }

    func touchMoved(to point: CGPoint) {
        points.append(point)
    }

    func touchEnded(at point: CGPoint) -> GestureResult {
        points.append(point)
        let result = analyzeGesture()
        points.removeAll()
        return result
    }

    func touchCancelled() {
        points.removeAll()
    }

    /// What the stroke so far would type if the finger lifted at `point`,
    /// without ending it. Used to tell which letter a held finger is on.
    func provisionalResult(at point: CGPoint) -> GestureResult {
        guard !points.isEmpty else { return .none }
        let saved = points
        points.append(point)
        let result = analyzeGesture()
        points = saved
        return result
    }

    // MARK: - Analysis

    private func analyzeGesture() -> GestureResult {
        guard let start = points.first, let end = points.last else {
            return .none
        }

        // Check special regions first
        if spaceBarRegion.contains(start) || spaceBarGutterRegion.contains(start) {
            return analyzeSpaceBarGesture()
        }
        if ownsStroke(start: start, diamond: globeRegion, wholeDrawnShape: true) {
            return analyzeGlobeGesture()
        }
        if ownsStroke(start: start, diamond: resizeRegion) {
            return analyzeResizeGesture()
        }

        // These diamonds sit between four character keys. Give stationary
        // thumb taps a larger target, while leaving all swipe ownership alone.
        if let commandPosition = forgivingCommandTap(from: start, to: end) {
            return .tap(commandPosition)
        }

        if let chordGesture = analyzeKeyboardChordGesture() {
            return .specialSwipe(chordGesture)
        }

        guard let startKey = keyAt(start) else { return .none }

        let totalDistance = distance(start, end)
        let maxDistance = maxDistance(from: start)

        // Simple tap: minimal movement
        if totalDistance < tapDistanceThreshold && maxDistance < tapDistanceThreshold {
            return .tap(startKey)
        }

        let startRegion = keyRegions[startKey]

        // Loops resolve before key ownership. A circle drawn on an edge or
        // corner key — the top-right "i" most of all — routinely bulges into a
        // neighbour or off the grid entirely, so the gesture belongs to the key
        // the finger touched down on, not wherever it happened to lift.
        if let region = startRegion, isCircularMotion(in: region) {
            return .circle(startKey)
        }

        let endKey = keyAt(end)
        let subcell = firstSubcellDirection(from: startKey)

        // A loop that fell short of a full turn is still a loop, and a loop has
        // no direction to speak of: which way it bulged depends on where on the
        // key the finger came down, not on what the user was reaching for.
        // Resolve it as the key's own capital rather than letting the bulge pick
        // a secondary letter or an unlabeled symbol.
        if let region = startRegion, isLoopLikeMotion(in: region) {
            return .circle(startKey)
        }

        // Finger returned to the same key: resolve against the 3x3 subcells.
        if endKey == startKey {
            if let subcell {
                // `didReturnTowardStart` looks for a hairpin, so it misses a
                // stroke that curved its way home. Landing back on touchdown is
                // itself the signal: a swipe that means a symbol travels to it
                // and stays there.
                if didReturnTowardStart(from: start, to: end, key: startKey)
                    || liftedNearTouchdown(from: start, to: end, key: startKey) {
                    return .swipeBack(fromKey: startKey, direction: subcell.direction, reach: subcell.reach)
                }
                return .swipe(fromKey: startKey, direction: subcell.direction, reach: subcell.reach)
            }
            return .tap(startKey)
        }

        if let subcell {
            return .swipe(fromKey: startKey, direction: subcell.direction, reach: subcell.reach)
        }

        // The finger lifted on a different key without ever travelling far
        // enough to commit to a swipe. That is a tap that drifted over a key
        // border, not a swipe: the same drift in the middle of the key types
        // the key's letter, so it must here too. Treating border crossings as
        // committed turned edge taps that rolled 15-19pt into border letters.
        return .tap(startKey)
    }

    // MARK: - Special Gesture Analysis

    private func analyzeSpaceBarGesture() -> GestureResult {
        guard let start = points.first, let end = points.last else { return .none }

        let dx = end.x - start.x
        let dy = end.y - start.y
        let totalDist = distance(start, end)

        // Check for swipe up and back. Use the spacebar bounds instead of
        // exact start/end distance so a straight there-and-back path still
        // counts even when it lands close enough to look like a tap.
        let returnedToSpace = (!spaceBarRegion.isEmpty && spaceBarRegion.insetBy(dx: -12, dy: -12).contains(end))
            || (!spaceBarGutterRegion.isEmpty && spaceBarGutterRegion.insetBy(dx: -12, dy: -12).contains(end))
        let cameBack = returnedToSpace && hasUpwardExcursion()
        if cameBack {
            return .specialSwipe(.spaceSwipeUpAndBack)
        }

        if totalDist < spaceGestureDistance {
            // Tap on spacebar
            return .tap(GridPosition(row: 3, col: 0)) // spacebar position
        }

        if abs(dx) >= spaceGestureDistance, abs(dx) > abs(dy) * 1.2 {
            return .specialSwipe(dx < 0 ? .spaceCursorLeft : .spaceCursorRight)
        }

        if dy < -spaceGestureDistance, abs(dy) > abs(dx) {
            return .specialSwipe(.spaceSwipeUp)
        }

        return .tap(GridPosition(row: 3, col: 0))
    }

    private func analyzeGlobeGesture() -> GestureResult {
        guard let start = points.first, let end = points.last else { return .none }

        let dx = end.x - start.x
        let dy = end.y - start.y
        let totalDist = distance(start, end)

        // Check for circle before tap: a good loop often ends near its start.
        if isGlobeRing()
            || isCircularMotion(in: globeRegion)
            || isClosedLoopGesture(in: globeRegion) {
            return .specialSwipe(.globeCircle)
        }

        if let horizontalToggle = globeBackAndForthSwipe(from: start, to: end) {
            return .specialSwipe(horizontalToggle)
        }

        if totalDist < tapDistanceThreshold {
            return .tap(GridPosition(row: 0, col: 3)) // globe position
        }

        // Directional swipes
        if abs(dx) > abs(dy) {
            if dx > minSwipeDistance {
                return .specialSwipe(.globeSwipeRight)
            } else if dx < -minSwipeDistance {
                return .specialSwipe(.globeSwipeLeft)
            }
        } else {
            if dy < -resizeSwipeDistance {
                return .specialSwipe(.globeSwipeUp)
            } else if dy > resizeSwipeDistance {
                return .specialSwipe(.globeSwipeDown)
            }
        }

        return .none
    }

    private func analyzeResizeGesture() -> GestureResult {
        guard let start = points.first, let end = points.last else { return .none }

        let dx = end.x - start.x
        let dy = end.y - start.y
        let totalDist = distance(start, end)

        if let horizontalToggle = resizeBackAndForthSwipe(from: start, to: end) {
            return .specialSwipe(horizontalToggle)
        }

        if totalDist < tapDistanceThreshold {
            return .tap(GridPosition(row: 3, col: 3))
        }

        if abs(dx) > abs(dy) {
            if dx > minSwipeDistance {
                return .specialSwipe(.globeSwipeRight)
            } else if dx < -minSwipeDistance {
                return .specialSwipe(.globeSwipeLeft)
            }
        } else {
            if dy < -resizeSwipeDistance {
                return .specialSwipe(.globeSwipeUp)
            } else if dy > resizeSwipeDistance {
                return .specialSwipe(.globeSwipeDown)
            }
            // Too short to resize, too long to be a tap: nothing, rather
            // than the diamond's own action.
            if abs(dy) > minSwipeDistance { return .none }
        }

        return .tap(GridPosition(row: 3, col: 3))
    }

    /// How far a stroke on the globe or bottom-right diamond must travel up
    /// or down to resize the keyboard: half a key, never less than a swipe.
    /// At 20pt a letter swipe that started on a diamond's edge was enough to
    /// resize, and with the keyboard already at its cap it only flashed
    /// "Tallest that fits below the fold".
    private var resizeSwipeDistance: CGFloat {
        max(minSwipeDistance, averageMainKeyHeight() * 0.5)
    }

    /// Whether a stroke that starts at `start` belongs to the command diamond
    /// in `diamond` rather than a letter key. The hit square's corners lie on
    /// the four letter keys around it, and a stroke from there used to be
    /// read as a globe or resize gesture even though a tap there types the
    /// letter. The diamond takes it only when the touch is well inside the
    /// diamond's shape, or in the gap where no letter key is.
    ///
    /// "Well inside" was the inner 75% of the hit square's diamond, about a
    /// third of the diamond drawn on screen, so most swipes down from the
    /// globe that started on the visible globe went to the letter under it:
    /// four tries typed "Ldld" (n and o swiped down). The diamond now owns
    /// every stroke that starts on its drawn shape.
    ///
    /// Only the globe takes its whole drawn shape. The bottom-right diamond
    /// keeps the inner part: given all of it, strokes starting near the
    /// corners of "o" that typed letters in build 105 went to the diamond.
    private func ownsStroke(start: CGPoint, diamond: CGRect, wholeDrawnShape: Bool = false) -> Bool {
        guard !diamond.isEmpty else { return false }
        if wholeDrawnShape {
            let normalizedX = abs(start.x - diamond.midX) / (diamond.width / 2)
            let normalizedY = abs(start.y - diamond.midY) / (diamond.height / 2)
            if normalizedX + normalizedY <= Self.drawnDiamondReach { return true }
        }
        guard diamond.contains(start) else { return false }
        if isPointDeepInsideDiamond(start, rect: diamond) { return true }
        return !keyRegions.contains { isMainGridPosition($0.key) && $0.value.contains(start) }
    }

    /// The diamond drawn on screen, in half-sides of its hit square: the hit
    /// square is 0.44 of a key and the drawn diamond reaches about 0.28 of a
    /// key from its centre.
    static let drawnDiamondReach: CGFloat = 1.25

    private func analyzeKeyboardChordGesture() -> GestureResult.SpecialSwipe? {
        guard points.count >= 2,
              let start = points.first,
              let end = points.last else { return nil }

        let bounds = pathBounds()
        let dx = end.x - start.x
        let dy = end.y - start.y
        let crossed = crossedMainGridKeys()
        let horizontalThreshold = averageMainKeyWidth() * 2.15
        let verticalThreshold = averageMainKeyHeight() * 2.15

        if abs(dx) >= horizontalThreshold,
           bounds.width >= horizontalThreshold,
           bounds.width > bounds.height * 1.35 {
            for row in 0..<3 {
                let cols = Set(crossed.filter { $0.row == row }.map(\.col))
                if cols == Set(0..<3) {
                    return .keyboardSpace
                }
            }
        }

        if abs(dy) >= verticalThreshold,
           bounds.height >= verticalThreshold,
           bounds.height > bounds.width * 1.35 {
            for col in 0..<3 {
                let rows = Set(crossed.filter { $0.col == col }.map(\.row))
                if rows == Set(0..<3) {
                    return .keyboardBackspace
                }
            }
        }

        return nil
    }

    private func resizeBackAndForthSwipe(from start: CGPoint, to end: CGPoint) -> GestureResult.SpecialSwipe? {
        guard points.count >= 4 else { return nil }

        var maxLeft: CGFloat = 0
        var maxRight: CGFloat = 0
        var maxVertical: CGFloat = 0

        for point in points {
            let dx = point.x - start.x
            maxLeft = max(maxLeft, -dx)
            maxRight = max(maxRight, dx)
            maxVertical = max(maxVertical, abs(point.y - start.y))
        }

        let horizontalExcursion = max(maxLeft, maxRight)
        let returnedNearStart = distance(start, end) <= max(tapDistanceThreshold * 2, min(resizeRegion.width, resizeRegion.height) * 0.35)

        guard returnedNearStart,
              horizontalExcursion > minSwipeDistance,
              horizontalExcursion > maxVertical * 1.35 else {
            return nil
        }

        return maxRight >= maxLeft ? .globeSwipeRight : .globeSwipeLeft
    }

    private func globeBackAndForthSwipe(from start: CGPoint, to end: CGPoint) -> GestureResult.SpecialSwipe? {
        guard points.count >= 4 else { return nil }

        var maxLeft: CGFloat = 0
        var maxRight: CGFloat = 0
        var maxVertical: CGFloat = 0

        for point in points {
            let dx = point.x - start.x
            maxLeft = max(maxLeft, -dx)
            maxRight = max(maxRight, dx)
            maxVertical = max(maxVertical, abs(point.y - start.y))
        }

        let horizontalExcursion = max(maxLeft, maxRight)
        let returnedNearStart = distance(start, end) <= max(tapDistanceThreshold * 2, min(globeRegion.width, globeRegion.height) * 0.35)

        guard returnedNearStart,
              horizontalExcursion > minSwipeDistance,
              horizontalExcursion > maxVertical * 1.35 else {
            return nil
        }

        return .globeBackAndForth
    }

    // MARK: - Helper: Find key at point

    private func keyAt(_ point: CGPoint) -> GridPosition? {
        let candidates = keyRegions.filter { pos, rect in
            guard rect.contains(point) else { return false }
            guard isCommandDiamond(pos) else { return true }
            return diamondContains(point, in: rect)
        }

        // If the point sits well inside a command diamond's center, the
        // user is aiming at the diamond (globe / abc / shift / enter), not
        // the surrounding letter cells — diamond wins.
        let diamondHit = candidates
            .filter { isCommandDiamond($0.key) }
            .min { lhs, rhs in
                distanceToCenter(point, lhs.value) < distanceToCenter(point, rhs.value)
            }
        if let diamond = diamondHit,
           isPointDeepInsideDiamond(point, rect: diamond.value) {
            return diamond.key
        }

        return candidates.sorted { lhs, rhs in
            let leftPriority = hitPriority(for: lhs.key)
            let rightPriority = hitPriority(for: rhs.key)
            if leftPriority != rightPriority {
                return leftPriority < rightPriority
            }
            return area(lhs.value) < area(rhs.value)
        }.first?.key
    }

    private func distanceToCenter(_ point: CGPoint, _ rect: CGRect) -> CGFloat {
        let dx = point.x - rect.midX
        let dy = point.y - rect.midY
        return sqrt(dx * dx + dy * dy)
    }

    private func isPointDeepInsideDiamond(_ point: CGPoint, rect: CGRect) -> Bool {
        guard rect.width > 0, rect.height > 0 else { return false }
        let normalizedX = abs(point.x - rect.midX) / (rect.width / 2)
        let normalizedY = abs(point.y - rect.midY) / (rect.height / 2)
        // Inner 75% of the diamond — clearly aimed at the command.
        return normalizedX + normalizedY <= 0.75
    }

    private func hitPriority(for pos: GridPosition) -> Int {
        // Lower number = higher priority (wins the hit test).
        // Letter/main-grid cells: 0 (highest) — they win over diamonds when overlapping.
        // Backspace column (row 2): 1 — above-keyboard column commands.
        // Diamond command keys (globe, 123, enter, shift): 2 (lowest) — only fire if no letter cell hit.
        guard isCommandPosition(pos) else { return 0 }
        return pos.row == 2 ? 1 : 2
    }

    private func isCommandPosition(_ pos: GridPosition) -> Bool {
        pos.col == 3 || pos.col == -1
    }

    private func isMainGridPosition(_ pos: GridPosition) -> Bool {
        (0..<3).contains(pos.row) && (0..<3).contains(pos.col)
    }

    private func isCommandDiamond(_ pos: GridPosition) -> Bool {
        isCommandPosition(pos) && pos.row != 2
    }

    private func diamondContains(_ point: CGPoint, in rect: CGRect) -> Bool {
        guard rect.width > 0, rect.height > 0 else { return false }
        let normalizedX = abs(point.x - rect.midX) / (rect.width / 2)
        let normalizedY = abs(point.y - rect.midY) / (rect.height / 2)
        return normalizedX + normalizedY <= 1.08
    }

    private func forgivingCommandTap(from start: CGPoint, to end: CGPoint) -> GridPosition? {
        let movementLimit = tapDistanceThreshold * 1.35
        guard distance(start, end) <= movementLimit,
              maxDistance(from: start) <= movementLimit else {
            return nil
        }

        return forgivingCommandRegions
            .filter { _, region in
                diamondContains(start, in: region) && diamondContains(end, in: region)
            }
            .min { lhs, rhs in
                distanceToCenter(start, lhs.value) < distanceToCenter(start, rhs.value)
            }?
            .key
    }

    private func area(_ rect: CGRect) -> CGFloat {
        rect.width * rect.height
    }

    private func crossedMainGridKeys() -> Set<GridPosition> {
        let mainRegions = keyRegions.filter { isMainGridPosition($0.key) }
        guard !mainRegions.isEmpty else { return [] }

        var crossed = Set<GridPosition>()
        let expandedRegions = mainRegions.mapValues { $0.insetBy(dx: -8, dy: -8) }

        for point in points {
            for (pos, rect) in expandedRegions where rect.contains(point) {
                crossed.insert(pos)
            }
        }

        guard points.count >= 2 else { return crossed }

        for index in 1..<points.count {
            let start = points[index - 1]
            let end = points[index]
            for (pos, rect) in expandedRegions where segmentIntersectsRect(from: start, to: end, rect: rect) {
                crossed.insert(pos)
            }
        }

        return crossed
    }

    private func averageMainKeyWidth() -> CGFloat {
        let widths = keyRegions.filter { isMainGridPosition($0.key) }.map(\.value.width)
        guard !widths.isEmpty else { return minSwipeDistance * 3 }
        return widths.reduce(0, +) / CGFloat(widths.count)
    }

    private func averageMainKeyHeight() -> CGFloat {
        let heights = keyRegions.filter { isMainGridPosition($0.key) }.map(\.value.height)
        guard !heights.isEmpty else { return minSwipeDistance * 3 }
        return heights.reduce(0, +) / CGFloat(heights.count)
    }

    private func segmentIntersectsRect(from start: CGPoint, to end: CGPoint, rect: CGRect) -> Bool {
        if rect.contains(start) || rect.contains(end) {
            return true
        }

        let corners = [
            CGPoint(x: rect.minX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.maxY)
        ]

        for index in corners.indices {
            let next = corners[(index + 1) % corners.count]
            if segmentsIntersect(start, end, corners[index], next) {
                return true
            }
        }

        return false
    }

    private func segmentsIntersect(_ p1: CGPoint, _ p2: CGPoint, _ q1: CGPoint, _ q2: CGPoint) -> Bool {
        let d1 = orientation(p1, p2, q1)
        let d2 = orientation(p1, p2, q2)
        let d3 = orientation(q1, q2, p1)
        let d4 = orientation(q1, q2, p2)

        return d1 * d2 <= 0 && d3 * d4 <= 0
    }

    private func orientation(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> CGFloat {
        (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
    }

    private func firstSubcellDirection(from key: GridPosition) -> (direction: SwipeDirection, reach: CGFloat)? {
        guard let region = keyRegions[key], let start = points.first else { return nil }
        let center = CGPoint(x: region.midX, y: region.midY)
        let halfSide = min(region.width, region.height) / 2
        let activation = max(subcellActivationDistance, halfSide * subcellActivationReach)

        var farthestPoint: CGPoint?
        var farthestDistance: CGFloat = 0

        for point in points.dropFirst() {
            let travelDistance = distance(start, point)
            guard travelDistance >= activation else { continue }

            if travelDistance > farthestDistance {
                farthestDistance = travelDistance
                farthestPoint = point
            }
        }

        guard let point = farthestPoint else { return nil }

        // Require deliberate travel from touchdown, then resolve the target
        // mostly from the stroke itself, with a lighter pull from the key
        // centre so a long stroke toward a corner label still lands on it.
        let dx = Double((point.x - start.x) + (point.x - center.x) * centerAimWeight)
        let dy = Double((point.y - start.y) + (point.y - center.y) * centerAimWeight)
        // Convert to math-style angle (y up positive).
        let angle = atan2(-dy, dx)
        let reach = normalizedReach(farthestDistance, in: region)
        return (resolveDirection(angle: angle, on: key, reach: reach), reach)
    }

    /// The 45° sector for `angle`, unless that sector would type nothing for
    /// this stroke and a labeled neighbour's centre line is within
    /// `labeledSectorHalfWidth`. A hidden target's sector belongs to it once
    /// the stroke reaches far enough to type it.
    func resolveDirection(angle: Double, on key: GridPosition, reach: CGFloat) -> SwipeDirection {
        let sector = SwipeDirection.fromAngle(angle)
        let labeled = labeledDirections(key)
        guard !labeled.isEmpty, !labeled.contains(sector) else { return sector }
        if reach >= hiddenTargetMinimumReach(), hiddenTargetDirections(key).contains(sector) {
            return sector
        }

        let nearest = labeled
            .map { ($0, angularDistance(angle, $0.angle)) }
            .min { $0.1 < $1.1 }
        if let nearest, nearest.1 <= labeledSectorHalfWidth {
            return nearest.0
        }
        return sector
    }

    private func angularDistance(_ a: Double, _ b: Double) -> Double {
        var d = (a - b).truncatingRemainder(dividingBy: 2 * .pi)
        if d < 0 { d += 2 * .pi }
        return min(d, 2 * .pi - d)
    }

    /// Peak travel from touchdown expressed in key half-sides.
    private func normalizedReach(_ travel: CGFloat, in region: CGRect) -> CGFloat {
        let halfSide = min(region.width, region.height) / 2
        guard halfSide > 0 else { return 0 }
        return travel / halfSide
    }

    private func subcellDirection(for point: CGPoint, in region: CGRect) -> SwipeDirection? {
        guard region.width > 0, region.height > 0 else { return nil }

        let normalizedX = min(max((point.x - region.minX) / region.width, 0), 0.999)
        let normalizedY = min(max((point.y - region.minY) / region.height, 0), 0.999)
        let col = Int(normalizedX * 3)
        let row = Int(normalizedY * 3)

        switch (row, col) {
        case (0, 0): return .topLeft
        case (0, 1): return .top
        case (0, 2): return .topRight
        case (1, 0): return .left
        case (1, 2): return .right
        case (2, 0): return .bottomLeft
        case (2, 1): return .bottom
        case (2, 2): return .bottomRight
        default:     return nil
        }
    }

    /// Whether the finger lifted back on the spot it came down on.
    private func liftedNearTouchdown(from start: CGPoint, to end: CGPoint, key: GridPosition) -> Bool {
        guard let region = keyRegions[key] else { return false }
        let minSide = min(region.width, region.height)

        // Landing back on touchdown only means "there and back" if the finger
        // actually went somewhere first. This is the one capital path with no
        // excursion test of its own — `didReturnTowardStart` has always had
        // one — so hold it to the same outbound distance, or a tap that
        // wobbled just past the swipe bar and settled home types a capital.
        guard maxDistance(from: start) >= max(minSwipeDistance * 1.4, minSide * 0.30) else {
            return false
        }

        return distance(start, end) <= max(tapDistanceThreshold, minSide * 0.28)
    }

    private func didReturnTowardStart(from start: CGPoint, to end: CGPoint, key: GridPosition) -> Bool {
        guard let region = keyRegions[key] else { return false }
        let minSide = min(region.width, region.height)
        guard let peakIndex = points.indices.max(by: {
            distance(start, points[$0]) < distance(start, points[$1])
        }) else { return false }

        let peak = points[peakIndex]
        let outboundDistance = distance(start, peak)
        let endDistance = distance(start, end)
        let returnDistance = distance(peak, end)

        // Capital swipe-back must be a deliberate excursion followed by a real
        // retrace. This keeps quick taps with a small directional wobble from
        // becoming uppercase secondary letters.
        guard peakIndex < points.index(before: points.endIndex),
              outboundDistance >= max(minSwipeDistance * 1.4, minSide * 0.30),
              returnDistance >= outboundDistance * 0.55,
              endDistance <= max(tapDistanceThreshold * 1.35, outboundDistance * 0.42) else {
            return false
        }

        let outwardX = peak.x - start.x
        let outwardY = peak.y - start.y
        let returnX = end.x - peak.x
        let returnY = end.y - peak.y
        let denominator = max(outboundDistance * returnDistance, 0.001)
        let directionAgreement = (outwardX * returnX + outwardY * returnY) / denominator
        return directionAgreement <= -0.45
    }

    // MARK: - Helper: Circle detection

    /// Shape summary of the current path, measured against the key it started on.
    private struct LoopMetrics {
        /// Gap between touchdown and lift. A closed loop ends on top of its
        /// start; an arc the finger let go of early ends up to a diameter away.
        let endDistance: CGFloat
        let minRegionSide: CGFloat
        let hasLoopExtent: Bool
        let hasLoopLength: Bool
        /// Signed turning, in radians, accumulated along the sampled path.
        let totalTurn: Double
        /// How much of the turning went the same way; ~1 for a clean loop.
        let turnConsistency: Double
        /// Enclosed area over bounding-box area: ~0.79 for a circle, ~0 for a
        /// there-and-back retrace, which is what separates the two gestures
        /// when both cover the same ground and return to the same spot.
        let fillRatio: Double
        /// The largest single-sample turn as a share of all the turning. A ring
        /// spreads its turning evenly and lands near 0.2; a there-and-back
        /// spends most of it on one hairpin and lands past 0.5, even when the
        /// return leg bows out far enough to enclose area.
        let peakTurnShare: Double
        /// Narrowest side of the stroke's bounding box. A full ring proves
        /// itself by turning and may stay small; a partial loop has only weak
        /// turn evidence, so it has to be big enough to rule out a tap wobble.
        let boundsMinSide: CGFloat
    }

    private func loopMetrics(in region: CGRect) -> LoopMetrics? {
        guard points.count >= 6,
              region.width > 0,
              region.height > 0,
              let start = points.first,
              let end = points.last else { return nil }

        let bounds = pathBounds()
        let minRegionSide = min(region.width, region.height)
        // Loops are sized by the finger, not by the key. Scaling this bar to the
        // key made big keys — and the cramped corner ones people flatten their
        // circles on — reject perfectly good rings for being "too small".
        let minLoopSize = max(minRegionSide * 0.18, 14)

        var totalAngle: Double = 0
        var totalAbsoluteAngle: Double = 0
        var largestAngle: Double = 0

        // Resample by distance travelled rather than by index. Touch samples
        // arrive faster than the finger moves, so evenly-indexed points on a
        // small loop sit a pixel or two apart and their headings are mostly
        // sensor noise — which is what used to make a perfectly good circle
        // read as inconsistent turning.
        let spacing = max(6, minRegionSide * 0.12)
        var sampledPoints: [CGPoint] = [start]
        for point in points.dropFirst() where distance(sampledPoints[sampledPoints.count - 1], point) >= spacing {
            sampledPoints.append(point)
        }
        if let last = sampledPoints.last,
           last != end,
           distance(last, end) >= spacing * 0.5 {
            sampledPoints.append(end)
        }

        guard sampledPoints.count >= 4 else { return nil }

        for i in 1..<(sampledPoints.count - 1) {
            let prev = sampledPoints[i - 1]
            let curr = sampledPoints[i]
            let next = sampledPoints[i + 1]

            let v1x = Double(curr.x - prev.x)
            let v1y = Double(curr.y - prev.y)
            let v2x = Double(next.x - curr.x)
            let v2y = Double(next.y - curr.y)

            let cross = v1x * v2y - v1y * v2x
            let dot = v1x * v2x + v1y * v2y
            let angle = atan2(cross, dot)
            totalAngle += angle
            totalAbsoluteAngle += abs(angle)
            largestAngle = max(largestAngle, abs(angle))
        }

        let boundsArea = Double(bounds.width * bounds.height)
        let fillRatio = boundsArea > 0 ? enclosedArea() / boundsArea : 0

        return LoopMetrics(
            endDistance: distance(start, end),
            minRegionSide: minRegionSide,
            hasLoopExtent: bounds.width >= minLoopSize && bounds.height >= minLoopSize,
            // Measured against the stroke's own bounding box rather than the
            // key: going round a box costs far more travel than crossing it, so
            // this separates rings from straight strokes at any loop size.
            hasLoopLength: pathLength() >= (bounds.width + bounds.height) * 1.1,
            totalTurn: totalAngle,
            turnConsistency: abs(totalAngle) / max(totalAbsoluteAngle, 0.001),
            fillRatio: fillRatio,
            peakTurnShare: largestAngle / max(totalAbsoluteAngle, 0.001),
            boundsMinSide: min(bounds.width, bounds.height)
        )
    }

    /// A ring drawn on the globe, either way round, wherever the finger lifts.
    ///
    /// The letter-key tests want the loop to close, since a loop that ends
    /// far from touchdown there could be a swipe that curved. The globe has
    /// no such swipe: its strokes are straight (resize, full width) or a
    /// there-and-back (split). So here about three quarters of a turn of steady
    /// turning is enough, and a thumb that overshoots past a full turn, or
    /// lifts short of closing, still flips the keyboard. In a simulated sweep
    /// of hand-drawn circles (0.75 to 1.8 turns, ovals, drift, jitter) the
    /// closed-loop tests alone missed 42% of them, the same share clockwise
    /// and counter-clockwise; with this test 5%, all of them short arcs.
    /// A there-and-back turns about half a turn in one hairpin, so the
    /// peak-share bar keeps it the split toggle.
    private func isGlobeRing() -> Bool {
        guard let metrics = loopMetrics(in: globeRegion),
              metrics.hasLoopExtent,
              metrics.hasLoopLength else {
            return false
        }
        return abs(metrics.totalTurn) >= 1.4 * .pi
            && metrics.turnConsistency >= 0.70
            && metrics.peakTurnShare < 0.5
    }

    private func isCircularMotion(in region: CGRect) -> Bool {
        guard let metrics = loopMetrics(in: region),
              metrics.hasLoopExtent,
              metrics.hasLoopLength else {
            return false
        }

        let turn = abs(metrics.totalTurn)
        let closedLoopGap = max(tapDistanceThreshold * 1.5, metrics.minRegionSide * 0.32)

        // A compact loop can arrive with only a handful of sampled points.
        // Require sustained turning in one direction so taps, hooks, and
        // there-and-back strokes cannot masquerade as center-key capitals.
        if metrics.endDistance <= closedLoopGap,
           turn > 1.25 * .pi,
           metrics.turnConsistency >= 0.72 {
            return true
        }

        // Circles on edge and corner keys get cut short — there is less room to
        // swing the finger, so the finger lifts before closing the ring and the
        // gap alone can be most of a diameter. Accept those on the strength of
        // the area they sweep: a retrace or a straight stroke encloses nothing,
        // so neither reaches this bar however far it travels.
        return metrics.endDistance <= max(tapDistanceThreshold * 2, metrics.minRegionSide * 0.75)
            && turn > 0.90 * .pi
            && metrics.turnConsistency >= 0.70
            && metrics.fillRatio >= 0.35
    }

    /// A rounded stroke that swept real area but stayed under the circle bar.
    /// Treated as a capital rather than a direction: the turning is spread
    /// along the path like a ring's, so there is no one direction the user was
    /// reaching for.
    private func isLoopLikeMotion(in region: CGRect) -> Bool {
        guard let metrics = loopMetrics(in: region),
              metrics.hasLoopExtent,
              metrics.hasLoopLength,
              metrics.endDistance <= max(tapDistanceThreshold * 2, metrics.minRegionSide * 0.75) else {
            return false
        }

        // `hasLoopExtent` lets a ring be finger-sized, which is right for a
        // closed loop: the turning alone proves the intent. Most of a turn does
        // not, so a partial loop has to travel at least as far as a swipe does
        // before it may mean anything other than the key's own tap character.
        // Without this the roll off a fast tap — a shallow arc barely 20pt
        // across — arrives here and comes back capitalised.
        let halfSide = metrics.minRegionSide / 2
        let committedExtent = max(subcellActivationDistance, halfSide * subcellActivationReach)
        guard metrics.boundsMinSide >= committedExtent else { return false }

        return abs(metrics.totalTurn) > 0.75 * .pi
            && metrics.turnConsistency >= 0.62
            && metrics.fillRatio >= 0.18
            && metrics.peakTurnShare <= 0.40
    }

    /// Shoelace area of the path, closed back to its first point. Coordinates
    /// are taken relative to touchdown: the terms then stay the size of the
    /// gesture rather than the size of the screen.
    private func enclosedArea() -> Double {
        guard points.count >= 3, let origin = points.first else { return 0 }

        var doubledArea: Double = 0
        for index in points.indices {
            let current = points[index]
            let next = points[(index + 1) % points.count]
            let x1 = Double(current.x - origin.x)
            let y1 = Double(current.y - origin.y)
            let x2 = Double(next.x - origin.x)
            let y2 = Double(next.y - origin.y)
            doubledArea += x1 * y2 - x2 * y1
        }
        return abs(doubledArea) / 2
    }

    private func isClosedLoopGesture(in region: CGRect) -> Bool {
        guard points.count >= 6, let start = points.first, let end = points.last else {
            return false
        }

        let xs = points.map(\.x)
        let ys = points.map(\.y)
        guard let minX = xs.min(), let maxX = xs.max(),
              let minY = ys.min(), let maxY = ys.max() else {
            return false
        }

        let pathWidth = maxX - minX
        let pathHeight = maxY - minY
        let minLoopSize = max(min(region.width, region.height) * 0.22, minSwipeDistance)
        let returnedNearStart = distance(start, end) <= max(tapDistanceThreshold * 2, min(region.width, region.height) * 0.32)

        return returnedNearStart && pathWidth >= minLoopSize && pathHeight >= minLoopSize
    }

    // MARK: - Helper: Vertical excursion detection

    /// True when the stroke went up more than 30pt and then came most of
    /// the way back down. Rising alone is not enough: the space bar is about
    /// 85pt tall at larger heights, so a plain swipe up from its bottom edge
    /// rises past 30pt and still ends inside it. That used to count as "up
    /// and back" and hid every key label.
    private func hasUpwardExcursion() -> Bool {
        guard let start = points.first, let end = points.last else { return false }
        let threshold: CGFloat = 30
        let peakY = points.map(\.y).min() ?? start.y
        let rise = start.y - peakY
        guard rise > threshold else { return false }
        // The way back must be a real return stroke, not lift-off jitter.
        let drop = end.y - peakY
        return drop >= max(20, rise * 0.6)
    }

    // MARK: - Helper: Distance

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        return sqrt(dx * dx + dy * dy)
    }

    private func pathBounds() -> CGRect {
        guard let first = points.first else { return .zero }

        var minX = first.x
        var maxX = first.x
        var minY = first.y
        var maxY = first.y

        for point in points.dropFirst() {
            minX = min(minX, point.x)
            maxX = max(maxX, point.x)
            minY = min(minY, point.y)
            maxY = max(maxY, point.y)
        }

        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func pathLength() -> CGFloat {
        guard points.count >= 2 else { return 0 }

        var total: CGFloat = 0
        for index in 1..<points.count {
            total += distance(points[index - 1], points[index])
        }
        return total
    }

    private func maxDistance(from start: CGPoint) -> CGFloat {
        points.map { distance(start, $0) }.max() ?? 0
    }
}

// MARK: - Space Bar Cursor Control

/// Follows a finger on the space bar while it is still down and turns its
/// motion into cursor moves, in one of three ways:
///
/// - A quick flick left or right is left alone here: `GestureEngine` reads it
///   on lift as a one-character move, as before.
/// - A quick back-and-forth, or a small circle, moves one word for every
///   out-and-back. A back-and-forth moves the way its first leg went; a
///   circle moves right when it turns clockwise and left when it turns
///   counter-clockwise.
/// - A slow drag, or a hold followed by a drag, works like a trackpad: once
///   the finger has been down for `trackpadDelay`, the cursor follows it one
///   character per `trackpadStep` points.
///
/// - A hold that stays still for `trackpadDelay` opens the joystick. Side to
///   side it works like the trackpad; leaning up or down past
///   `lineDeadZone` moves a line at once, then repeats while the thumb stays
///   out there, faster the further it leans. The keyboard shows a ring above
///   the thumb while it is open.
///
/// A stroke that heads mostly upward is vetoed and left to `GestureEngine`,
/// so swipe up (symbols) and swipe up and back (key labels) keep working. A
/// joystick is never vetoed: the finger was still when it opened.
struct SpaceCursorTracker {
    enum Mode: Equatable {
        case undecided, trackpad, joystick, word, vetoed
    }

    enum Move: Equatable {
        case characters(Int)
        case words(Int)
        /// Lines up (negative) or down (positive).
        case lines(Int)
    }

    /// Travel a hold may have and still open the joystick: a resting thumb
    /// creeps a few points, a slow drag is already past this.
    static let joystickStillness: CGFloat = 8
    /// Lean up or down that moves a line, and the band side-to-side
    /// scrubbing stays inside.
    static let lineDeadZone: CGFloat = 18
    /// The least lean down that counts, when the thumb rests near the
    /// bottom edge of the keyboard and can't reach `lineDeadZone` below.
    static let minimumDownReach: CGFloat = 8
    /// Time between repeated lines at the dead zone and at full lean.
    static let lineRepeatSlow: TimeInterval = 0.40
    static let lineRepeatFast: TimeInterval = 0.10
    /// Lean past the dead zone at which lines repeat fastest.
    static let lineFullSpeedLean: CGFloat = 40

    /// How long the finger must be down before horizontal motion drives the
    /// cursor directly. Flicks and quick scrubs finish their first leg well
    /// inside this; someone sliding the cursor into place is still going.
    static let trackpadDelay: TimeInterval = 0.30
    /// Points of finger travel per character in trackpad mode.
    static let trackpadStep: CGFloat = 10
    /// Travel before trackpad mode moves the cursor at all, so a held space
    /// press whose thumb rolls a little still types a space.
    static let trackpadDeadZone: CGFloat = 14
    /// Horizontal travel that counts as one leg of a back-and-forth. Above
    /// the one-way roll of a thumb pressing the bar, below a short wiggle.
    static let scrubLeg: CGFloat = 22
    /// Travel that sets which way the first leg goes. Lower than `scrubLeg`
    /// so a small circle, which strays only its radius from where it began,
    /// still has a first leg; the reversal must still cover `scrubLeg`.
    static let scrubStart: CGFloat = 14
    /// Upward travel that marks a stroke as a swipe up, not cursor control,
    /// when it is also well over twice the stroke's width. A circle drawn
    /// from its bottom rises at most twice its width before it reverses.
    static let upwardVeto: CGFloat = 30

    private(set) var mode: Mode = .undecided
    /// True once this stroke has moved the cursor, so lifting must not also
    /// type a space or a one-character flick.
    private(set) var didMoveCursor = false

    private var start: CGPoint = .zero
    private var startTime: TimeInterval = 0
    private var points: [CGPoint] = []
    private var minX: CGFloat = 0
    private var maxX: CGFloat = 0
    private var minY: CGFloat = 0

    // Back-and-forth state.
    private var legDirection: CGFloat = 0
    private var legExtremeX: CGFloat = 0
    private var reversals = 0
    private var wordDirection: Int = 0

    // Trackpad state.
    private var trackpadAnchorX: CGFloat?
    private var trackpadMoved = 0
    /// Where side-to-side travel is measured from: the touchdown, or where
    /// the thumb came back into the band after moving lines.
    private var trackpadOriginX: CGFloat = 0

    // Joystick state.
    private var last: CGPoint = .zero
    private var travel: CGFloat = 0
    private var roomBelow: CGFloat = .infinity
    /// -1 while leaning up, 1 down, 0 inside the band.
    private(set) var lineDirection = 0
    private var nextLineTime: TimeInterval = 0

    var isActive: Bool { mode == .trackpad || mode == .word || mode == .joystick }

    /// Where the joystick opened and how far the thumb leans from there,
    /// for drawing it; nil while it is closed.
    var joystickLean: (center: CGPoint, lean: CGSize)? {
        guard mode == .joystick else { return nil }
        return (start, CGSize(width: last.x - start.x, height: last.y - start.y))
    }

    /// `roomBelow` is how far the keyboard reaches under the touchdown, so a
    /// thumb resting low can still lean down.
    mutating func begin(at point: CGPoint, time: TimeInterval, roomBelow: CGFloat = .infinity) {
        self = SpaceCursorTracker()
        start = point
        startTime = time
        points = [point]
        minX = point.x
        maxX = point.x
        minY = point.y
        last = point
        trackpadOriginX = point.x
        self.roomBelow = roomBelow
    }

    /// Called on a timer while the finger is down, since a thumb held still
    /// sends no samples: opens the joystick once the hold is long enough and
    /// repeats lines while it leans. Returns the move it causes, if any.
    mutating func tick(time: TimeInterval) -> Move? {
        guard !points.isEmpty else { return nil }
        switch mode {
        case .undecided:
            if time - startTime >= Self.trackpadDelay, travel <= Self.joystickStillness {
                mode = .joystick
            }
            return nil
        case .joystick:
            return repeatLine(time: time)
        default:
            return nil
        }
    }

    /// Feeds one finger sample and returns the cursor move it causes, if any.
    mutating func observe(_ point: CGPoint, time: TimeInterval) -> Move? {
        guard !points.isEmpty, mode != .vetoed else { return nil }
        points.append(point)
        minX = min(minX, point.x)
        maxX = max(maxX, point.x)
        minY = min(minY, point.y)
        last = point
        travel = max(travel, hypot(point.x - start.x, point.y - start.y))

        if mode == .joystick {
            return joystick(point, time: time)
        }

        if !didMoveCursor, mode != .word {
            let upward = start.y - minY
            if upward >= Self.upwardVeto, upward > (maxX - minX) * 2.5 {
                mode = .vetoed
                return nil
            }
        }

        switch mode {
        case .vetoed:
            return nil
        case .word:
            return trackScrub(point)
        case .trackpad:
            return trackpad(point)
        case .joystick:
            return joystick(point, time: time)
        case .undecided:
            if let move = trackScrub(point) {
                return move
            }
            if time - startTime >= Self.trackpadDelay {
                if travel <= Self.joystickStillness {
                    mode = .joystick
                    return joystick(point, time: time)
                }
                mode = .trackpad
                return trackpad(point)
            }
            return nil
        }
    }

    /// Inside the band it scrubs characters like the trackpad; past it, it
    /// moves lines.
    private mutating func joystick(_ point: CGPoint, time: TimeInterval) -> Move? {
        let dy = point.y - start.y
        let downReach = max(min(Self.lineDeadZone, roomBelow - 4), Self.minimumDownReach)
        let direction = dy <= -Self.lineDeadZone ? -1 : (dy >= downReach ? 1 : 0)
        if direction == 0 {
            if lineDirection != 0 {
                // Back in the band: scrub again from here, not from where
                // the thumb was before it leaned.
                lineDirection = 0
                trackpadOriginX = point.x
                trackpadAnchorX = nil
                trackpadMoved = 0
            }
            return trackpad(point, leadsVertically: false)
        }
        if direction != lineDirection {
            lineDirection = direction
            nextLineTime = time
        }
        return repeatLine(time: time)
    }

    private mutating func repeatLine(time: TimeInterval) -> Move? {
        guard lineDirection != 0, time >= nextLineTime else { return nil }
        let reach = abs(last.y - start.y) - Self.lineDeadZone
        let speed = min(max(reach / Self.lineFullSpeedLean, 0), 1)
        nextLineTime = time + Self.lineRepeatSlow - (Self.lineRepeatSlow - Self.lineRepeatFast) * Double(speed)
        didMoveCursor = true
        return .lines(lineDirection)
    }

    private mutating func trackpad(_ point: CGPoint, leadsVertically: Bool = true) -> Move? {
        let dx = point.x - trackpadOriginX
        if trackpadAnchorX == nil {
            // Horizontal must lead, or a slow swipe up would drag the cursor.
            guard abs(dx) >= Self.trackpadDeadZone,
                  !leadsVertically || abs(dx) > start.y - minY else { return nil }
            // Start one step back so crossing the dead zone moves at once.
            trackpadAnchorX = point.x - (dx > 0 ? 1 : -1) * Self.trackpadStep
        }
        guard let anchor = trackpadAnchorX else { return nil }
        let target = Int((point.x - anchor) / Self.trackpadStep)
        let delta = target - trackpadMoved
        guard delta != 0 else { return nil }
        trackpadMoved = target
        didMoveCursor = true
        return .characters(delta)
    }

    /// Counts horizontal reversals; every out-and-back is one word.
    private mutating func trackScrub(_ point: CGPoint) -> Move? {
        if legDirection == 0 {
            let dx = point.x - start.x
            guard abs(dx) >= Self.scrubStart else { return nil }
            legDirection = dx > 0 ? 1 : -1
            legExtremeX = point.x
            return nil
        }
        if (point.x - legExtremeX) * legDirection > 0 {
            legExtremeX = point.x
            return nil
        }
        guard (legExtremeX - point.x) * legDirection >= Self.scrubLeg else { return nil }

        reversals += 1
        if reversals == 1 {
            wordDirection = firstScrubDirection()
        }
        legDirection = -legDirection
        legExtremeX = point.x
        guard reversals % 2 == 1 else { return nil }
        mode = .word
        didMoveCursor = true
        return .words(wordDirection)
    }

    /// A round path moves by its turning sense (clockwise is right); a
    /// straight back-and-forth moves the way its first leg went.
    private func firstScrubDirection() -> Int {
        var area: CGFloat = 0
        var maxY = points[0].y
        for i in points.indices {
            let a = points[i]
            let b = points[(i + 1) % points.count]
            area += a.x * b.y - b.x * a.y
            maxY = max(maxY, a.y)
        }
        area /= 2
        let width = maxX - minX
        let height = maxY - minY
        // In screen coordinates (y down) a positive area turns clockwise.
        if height >= width * 0.4, abs(area) >= width * height * 0.35 {
            return area > 0 ? 1 : -1
        }
        // Called before `legDirection` flips, so it is still the first leg's.
        return legDirection > 0 ? 1 : -1
    }
}

// MARK: - Fingers Sharing the Keyboard

/// What a finger landed on, which decides how its touch is handled.
enum ActiveBridge: Equatable {
    case none, backspace, space, zero, enter, toolColumn, emojiPicker
    /// A touch that does nothing: under the emoji picker's edge, say.
    case inert

    var landingZone: TouchLanding.Zone {
        switch self {
        case .none, .space, .zero: return .typing
        case .backspace, .enter: return .edgeControl
        case .toolColumn, .emojiPicker, .inert: return .other
        }
    }
}

/// Where a finger came down, for deciding what a second finger means.
struct TouchLanding: Equatable {
    enum Zone: Equatable {
        /// The letter grid and the bottom row.
        case typing
        /// The backspace rail and the return corner, beside each split
        /// half's grid. A second contact there while that half's one thumb
        /// is already typing is the base of the thumb, not another finger.
        case edgeControl
        case other
    }

    var zone: Zone
    /// Whether it landed on the split keyboard's mirror half.
    var onMirror: Bool
    /// Size of the contact patch as it landed (`UITouch.majorRadius`), 0
    /// when unknown.
    var radius: CGFloat = 0
    /// For an edge contact on a split half: whether that half's rail is on
    /// its inner side, toward the middle of the screen, away from the hand
    /// that holds it. The left half with its rail on the right, say.
    var edgeOnInnerSide: Bool = false
}

/// The backspace rail and the return key below it, beside a grid. Both the
/// keyboard and the tests hit-test edge controls through this one type, so
/// a layout change to the column can't leave the tests checking a copy.
struct EdgeControlColumn: Equatable {
    /// The rail's extent.
    let railX: CGFloat
    let railWidth: CGFloat
    /// The return key's extent: under the rail, out to the grid.
    let cornerMinX: CGFloat
    let cornerMaxX: CGFloat
    /// Top of the rail (the top of the grid).
    let top: CGFloat
    /// Bottom of the rail and top of the return key (the bottom of the grid).
    let gridBottom: CGFloat
    /// Bottom of the return key (the bottom of the keyboard).
    let bottom: CGFloat
    /// The grid's edge on the rail's side. The key gap between it and the
    /// rail belongs to the rail.
    let gridEdgeX: CGFloat

    /// The column beside the grid at `layoutOriginX`, on its right when
    /// `railOnRight`.
    static func make(
        railOnRight: Bool,
        layoutOriginX: CGFloat,
        mainGridWidth: CGFloat,
        spacing: CGFloat,
        railWidth: CGFloat,
        top: CGFloat,
        gridBottom: CGFloat,
        bottom: CGFloat
    ) -> EdgeControlColumn {
        let railX = railOnRight
            ? layoutOriginX + mainGridWidth + spacing
            : max(layoutOriginX - spacing - railWidth, 0)
        return EdgeControlColumn(
            railX: railX,
            railWidth: railWidth,
            cornerMinX: railOnRight ? layoutOriginX + mainGridWidth : railX,
            cornerMaxX: railOnRight ? railX + railWidth : layoutOriginX,
            top: top,
            gridBottom: gridBottom,
            bottom: bottom,
            gridEdgeX: railOnRight ? layoutOriginX + mainGridWidth : layoutOriginX
        )
    }

    /// `.backspace` on the rail, `.enter` on the return key, nil elsewhere.
    func control(at point: CGPoint) -> ActiveBridge? {
        guard point.x >= cornerMinX, point.x <= cornerMaxX else { return nil }
        if point.y >= gridBottom, point.y <= bottom { return .enter }
        // As wide as return below it, but the grid's own edge stays with the
        // keys. The gap is drawn between keys and rail but is no dead zone:
        // no key reaches into it.
        if point.x != gridEdgeX, point.y >= top, point.y < gridBottom {
            return .backspace
        }
        return nil
    }
}

/// A thumb swiping backspace that lands just short of the rail, on the key
/// beside it, and runs onto the rail. The engine reads it as a swipe on
/// that key (")" or ">" on the split number layer), but the finger was
/// heard where it landed (13ms, no queued samples, build 128's report):
/// the thumb really came down on the key's rail-side edge. A stroke like
/// that which reaches the rail in its first half and lifts well inside it
/// is backspace, not a character.
enum RailRunIn {
    /// How deep inside the rail, past the grid's edge and as a share of a
    /// key's width, the lift must be. This is what tells the two apart:
    /// thumbs aimed at backspace lifted 55-75pt in (builds 128-130), and
    /// swipes for the key's own ")" lifted 4-28pt in (build 130's report;
    /// build 132, which deleted on any lift on the rail, ate every ")").
    static let minLiftIntoRail: CGFloat = 0.5
    /// Furthest from the rail, as a share of a key's width, the stroke may
    /// begin: on the key beside the rail, on its near side.
    static let maxStartFromRail: CGFloat = 0.75
    /// How far across toward the rail, as a share of a key's width, the
    /// stroke must travel from touchdown to lift.
    static let minTravelTowardRail: CGFloat = 0.5

    /// Whether `path` (touchdown to lift, all on the keys' coordinates) is
    /// a backspace stroke that began on the key beside the rail.
    /// `gridEdgeX` is the grid's edge on the rail's side; `onRail` tells
    /// whether a point is on the rail.
    static func isBackspace(
        path: [CGPoint],
        railOnRight: Bool,
        gridEdgeX: CGFloat,
        keyWidth: CGFloat,
        onRail: (CGPoint) -> Bool
    ) -> Bool {
        guard path.count >= 2, let start = path.first, let end = path.last,
              keyWidth > 0 else { return false }
        let fromRail = railOnRight ? gridEdgeX - start.x : start.x - gridEdgeX
        guard fromRail >= 0, fromRail <= keyWidth * maxStartFromRail, onRail(end) else { return false }
        let intoRail = railOnRight ? end.x - gridEdgeX : gridEdgeX - end.x
        guard intoRail >= keyWidth * minLiftIntoRail else { return false }
        // Across onto the rail. The thumb often hooks down the rail once
        // there (the trail in the build 128 report), so how far it went up
        // or down doesn't count against it.
        let toward = railOnRight ? end.x - start.x : start.x - end.x
        return toward >= keyWidth * minTravelTowardRail
    }
}

/// What a finger landing means while another is still down.
enum TouchRollover {
    enum Decision: Equatable {
        /// Type the earlier finger's gesture where it is now, then follow the
        /// new finger. This is two thumbs rolling over each other.
        case commitEarlier
        /// The new contact is not a finger typing; leave the gesture alone.
        case ignoreNew
        /// The earlier contact was not a finger typing; forget it without
        /// acting on it and follow the new finger.
        case dropEarlier
    }

    /// Each half of a split keyboard is typed with one thumb, so two contacts
    /// down at once on the same half are not two thumbs. When one of them is
    /// on a key and the other on that half's outer edge, the edge contact is
    /// the base of the thumb or the palm coming down as the thumb stretches
    /// for the far column: right thumb reaching "a" on the right half, say.
    /// Read as a rollover it deleted the letter just typed, and the next one.
    ///
    /// The other way round, a contact already on the edge when a key is
    /// touched, depends on whether it has moved. A still one is the hand
    /// resting there, and the thumb typing takes over. One that has
    /// travelled `swipingTravel` is the thumb swiping backspace, and the key
    /// contact is the base of that thumb dragging over the next key (the
    /// grid's outer column sits right against the rail). Following it typed
    /// what the base of the thumb drew there: a swipe left on backspace came
    /// out as ">" and "S" from "s" instead of deleting words.
    ///
    /// All of that is for a rail on the half's outer side, under the hand.
    /// A rail on the inner side (the left half's, when it is on the right)
    /// is the far end of the thumb's reach, and the hand can't rest there.
    /// The thumb lies flat across the grid to press it, so its pad touches
    /// the key beside the rail and slides toward the rail as the tip
    /// presses. There the rail contact is the thumb tip and the key contact
    /// its pad, whichever lands first. Read the outer way round, backspace
    /// was thrown away and the pad's slide was typed instead: ")" and "R"
    /// from "r", ">" from "s", with nothing deleted.
    /// `sinceEarlierLanded` is how long the earlier contact has been down,
    /// nil when unknown.
    static func decide(
        isSplit: Bool,
        earlier: TouchLanding,
        new: TouchLanding,
        earlierTravel: CGFloat = 0,
        sinceEarlierLanded: TimeInterval? = nil
    ) -> Decision {
        guard isSplit, earlier.onMirror == new.onMirror else { return .commitEarlier }
        switch (earlier.zone, new.zone) {
        case (.typing, .edgeControl):
            guard new.edgeOnInnerSide else { return .ignoreNew }
            // The pad landed a moment before the tip. A key that has been
            // down longer was pressed on purpose: type it, then follow.
            if let age = sinceEarlierLanded, age >= 0, age < padLeadWindow { return .dropEarlier }
            return .commitEarlier
        case (.edgeControl, .typing):
            if earlier.edgeOnInnerSide { return .ignoreNew }
            return earlierTravel >= swipingTravel ? .ignoreNew : .dropEarlier
        default: return .commitEarlier
        }
    }

    /// A key contact this fresh when the thumb tip reaches an inner rail is
    /// the pad of that same thumb, which touched down on its way there.
    static let padLeadWindow: TimeInterval = 0.25

    /// An edge contact that has moved this far is a thumb swiping backspace
    /// or return, not a hand resting on it.
    static let swipingTravel: CGFloat = 12

    /// A contact patch this big is the base of the thumb or the palm, not a
    /// thumb tip pressing a key. Thumb tips read about 10 to 30pt.
    static let palmRadius: CGFloat = 45

    /// An edge contact on a split half that lands this soon after that
    /// half's thumb lifted off a key is the hand settling, not the thumb:
    /// the thumb can't reach the rail from a key that fast. Typing the next
    /// key or backspace one-thumbed takes a quarter of a second or more.
    static let palmAfterLiftWindow: TimeInterval = 0.2

    /// Whether a split half's backspace or return contact is the hand
    /// resting on the screen edge rather than a thumb pressing the key.
    ///
    /// Since build 94 each split half's rail sits about 8pt from the screen
    /// edge, right under the hand holding the phone, and since build 98 a
    /// held backspace repeats. A contact there that the old rule let
    /// through, the base of the thumb landing just as it lifted off "l" in
    /// "model", became a held backspace and deleted "l" and "e".
    /// `sinceTypingLift` is the time since a thumb on the same half lifted
    /// off a key, nil when unknown or long ago.
    static func isPalm(isSplit: Bool, landing: TouchLanding, sinceTypingLift: TimeInterval?) -> Bool {
        // The hand rests on a half's outer side; nothing but a thumb tip
        // reaches a rail on the inner side.
        guard isSplit, landing.zone == .edgeControl, !landing.edgeOnInnerSide else { return false }
        if landing.radius >= palmRadius { return true }
        if let gap = sinceTypingLift, gap >= 0, gap < palmAfterLiftWindow { return true }
        return false
    }
}

/// Routes per-finger touches into the single logical gesture.
///
/// Typing order is touchdown order: when a new finger lands while another
/// is still down, the earlier gesture is committed where that finger is
/// now, and the new finger takes over. The earlier finger's later moves
/// and lift are ignored, so neither tap is lost and the second tap can't
/// be mistaken for a swipe out of the first key. `TouchRollover` picks out
/// the contacts that are not a second finger at all.
struct TouchSequencer<Touch: Hashable> {
    enum Phase {
        case began, moved, ended, cancelled
    }

    enum Step: Equatable {
        /// Start a gesture at this point (and feed the point as its first sample).
        case begin(CGPoint)
        case move(CGPoint)
        /// Lift: act on the gesture as it stands at this point.
        case finish(CGPoint)
        /// Forget the gesture without acting on it.
        case abandon
    }

    /// The finger driving the current logical gesture. Other fingers that are
    /// still down after being superseded are ignored until they lift.
    private(set) var primary: Touch?
    private(set) var isActive = false
    /// Where the driving finger was last seen.
    private(set) var lastPoint: CGPoint?
    /// The furthest the driving finger has been from where it landed.
    private var travel: CGFloat = 0
    private var startPoint: CGPoint?
    /// Samples heard from the driving finger since its touchdown.
    private var moves = 0
    private var landing = TouchLanding(zone: .other, onMirror: false)
    /// When the driving finger landed.
    private var landedAt: TimeInterval = 0
    /// When the driving finger was last heard from.
    private(set) var lastSampleTime: TimeInterval = 0
    /// When, and on which half, a thumb last lifted off a key.
    private var lastTypingLift: (onMirror: Bool, time: TimeInterval)?
    /// When a thumb last lifted off a key on either half, for the glitch
    /// recorder.
    var lastKeyLiftTime: TimeInterval? { lastTypingLift?.time }

    /// What the last `handle` call decided about a contact that was not
    /// simply followed, for the glitch recorder. Nil for an ordinary touch.
    enum Note: String, Equatable {
        /// An edge contact taken for the hand resting there.
        case ignoredAsPalm = "ignored as resting hand"
        case ignoredNew = "ignored beside the finger already down"
        case droppedEarlier = "took over, earlier contact dropped"
        case committedEarlier = "rolled over, earlier contact typed"
        case abandonedAsPalm = "dropped, spread to palm size"
        /// The touchdown was reported somewhere the finger was not.
        case relocated = "touchdown reported in the wrong place"
    }

    /// A first move at least this far from the touchdown...
    static var misplacedJump: CGFloat { 30 }
    /// ...this soon after it...
    static var misplacedWindow: TimeInterval { 0.05 }
    /// ...and this fast (points a second) is not a finger moving: the
    /// touchdown was reported in the wrong place. A thumb flick peaks near
    /// 2500pt/s mid-stroke and starts far slower.
    static var misplacedSpeed: CGFloat { 3000 }

    /// Whether a touchdown was reported away from the finger.
    ///
    /// On the iPhone Duo's inner display, taps on the right half's backspace
    /// arrived as a touchdown at one fixed spot on the key beside the rail
    /// (33pt short of it, ten times out of ten over three days), one move
    /// 53 to 101pt along the rail at exactly the same height, and the lift:
    /// a tap whose first position iOS had pinned to a line across the
    /// screen. Read as a swipe from the key it typed ")" or deleted a word
    /// part, by how deep the tap was. No finger covers that distance
    /// between touchdown and the very next sample.
    static func touchdownWasMisplaced(jump: CGFloat, after elapsed: TimeInterval) -> Bool {
        guard jump >= misplacedJump, elapsed <= misplacedWindow else { return false }
        return elapsed <= 0 || jump / CGFloat(elapsed) >= misplacedSpeed
    }
    private(set) var lastNote: Note?

    /// `time` is the touch's timestamp and `radius` its contact size now
    /// (`UITouch.timestamp`, `UITouch.majorRadius`).
    mutating func handle(
        _ touch: Touch,
        phase: Phase,
        at point: CGPoint,
        landing newLanding: @autoclosure () -> TouchLanding,
        isSplit: Bool,
        time: TimeInterval = 0,
        radius: CGFloat = 0
    ) -> [Step] {
        lastNote = nil
        switch phase {
        case .began:
            var steps: [Step] = []
            let newLanding = newLanding()
            // The hand resting on a split half's edge is never a finger: it
            // neither types nor interrupts the finger that is typing. Its
            // later moves and lift are ignored with it, as it never becomes
            // the primary.
            let sinceLift = lastTypingLift.flatMap {
                $0.onMirror == newLanding.onMirror ? time - $0.time : nil
            }
            if TouchRollover.isPalm(isSplit: isSplit, landing: newLanding, sinceTypingLift: sinceLift) {
                lastNote = .ignoredAsPalm
                return []
            }
            if isActive {
                switch TouchRollover.decide(
                    isSplit: isSplit, earlier: landing, new: newLanding, earlierTravel: travel,
                    sinceEarlierLanded: time - landedAt
                ) {
                case .ignoreNew:
                    lastNote = .ignoredNew
                    return []
                case .dropEarlier:
                    lastNote = .droppedEarlier
                    steps.append(.abandon)
                case .commitEarlier:
                    lastNote = .committedEarlier
                    steps.append(lastPoint.map(Step.finish) ?? .abandon)
                }
            }
            primary = touch
            isActive = true
            landedAt = time
            lastSampleTime = time
            landing = newLanding
            lastPoint = point
            startPoint = point
            travel = 0
            moves = 0
            steps.append(.begin(point))
            return steps

        case .moved:
            guard touch == primary, isActive else { return [] }
            // A backspace or return contact that spreads to palm size as the
            // hand settles is dropped before it can delete or repeat.
            if isSplit, landing.zone == .edgeControl, !landing.edgeOnInnerSide,
               radius >= TouchRollover.palmRadius {
                lastNote = .abandonedAsPalm
                reset()
                return [.abandon]
            }
            moves += 1
            // The first sample after a touchdown reported in the wrong place
            // is where the finger really is: start the gesture again there,
            // as the tap or stroke it is.
            if moves == 1, let start = startPoint,
               Self.touchdownWasMisplaced(
                   jump: hypot(point.x - start.x, point.y - start.y), after: time - landedAt
               ) {
                let relanding = newLanding()
                let sinceLift = lastTypingLift.flatMap {
                    $0.onMirror == relanding.onMirror ? time - $0.time : nil
                }
                if TouchRollover.isPalm(isSplit: isSplit, landing: relanding, sinceTypingLift: sinceLift) {
                    lastNote = .ignoredAsPalm
                    reset()
                    return [.abandon]
                }
                lastNote = .relocated
                landing = relanding
                lastPoint = point
                lastSampleTime = time
                startPoint = point
                travel = 0
                return [.abandon, .begin(point)]
            }
            lastPoint = point
            lastSampleTime = time
            if let start = startPoint {
                travel = max(travel, hypot(point.x - start.x, point.y - start.y))
            }
            return [.move(point)]

        case .ended:
            guard touch == primary else { return [] }
            let wasActive = isActive
            if wasActive, landing.zone == .typing {
                lastTypingLift = (landing.onMirror, time)
            }
            reset()
            return wasActive ? [.finish(point)] : []

        case .cancelled:
            guard touch == primary else { return [] }
            let wasActive = isActive
            reset()
            return wasActive ? [.abandon] : []
        }
    }

    /// Forgets the gesture of a driving finger that UIKit no longer tracks:
    /// its lift was never delivered (its touch view went away, or the event
    /// was lost). Left in place, that gesture stayed open: the next key
    /// touched typed it as a rollover, and every press on an outer
    /// backspace rail was ignored as a contact beside it, so the keyboard
    /// typed stray symbols and would not delete them. `live` is every finger
    /// UIKit is tracking now. Returns how long the lost finger had been
    /// silent when it was dropped, nil when nothing was dropped.
    mutating func dropLostPrimary(live: Set<Touch>, at time: TimeInterval) -> TimeInterval? {
        guard isActive, let primary, !live.contains(primary) else { return nil }
        let silent = time - lastSampleTime
        reset()
        lastNote = nil
        return silent
    }

    /// Forgets the gesture without acting on it: the keyboard is leaving
    /// the screen and no lift will arrive.
    mutating func cancelAll() {
        reset()
        lastNote = nil
    }

    private mutating func reset() {
        primary = nil
        isActive = false
        lastPoint = nil
        startPoint = nil
        travel = 0
        moves = 0
    }
}

// MARK: - Moving Up and Down a Line

/// Where ▲ and ▼ put the cursor. iOS lets a keyboard move the cursor only
/// by characters (counted in UTF-16 units) and read the text around it, so a
/// line is the text between two line breaks: a paragraph that wraps on screen
/// is one line here. The cursor keeps its column, or goes to the end of a
/// shorter line.
enum LineMotion {
    struct Plan: Equatable {
        /// Move the cursor by this many UTF-16 units first.
        var offset: Int
        /// When the line the cursor lands on may run past the text iOS
        /// handed over, read the text again after the first move and go to
        /// this column (see `columnOffset`).
        var column: Int?
    }

    /// One line up (`direction` < 0) or down.
    static func plan(direction: Int, before: String, after: String) -> Plan {
        let above = before.split(separator: "\n", omittingEmptySubsequences: false)
        let current = above.last.map(String.init) ?? ""
        let column = current.count
        if direction < 0 {
            // On the first line: to its start.
            guard above.count >= 2 else { return Plan(offset: -utf16(current)) }
            let toPreviousEnd = utf16(current) + 1
            let previous = String(above[above.count - 2])
            // Only a line with a break before it too is known to be whole.
            guard above.count >= 3 else { return Plan(offset: -toPreviousEnd, column: column) }
            let kept = min(column, previous.count)
            return Plan(offset: -(toPreviousEnd + utf16(String(previous.dropFirst(kept)))))
        } else {
            let below = after.split(separator: "\n", omittingEmptySubsequences: false)
            let rest = below.first.map(String.init) ?? ""
            // On the last line: to its end.
            guard below.count >= 2 else { return Plan(offset: utf16(rest)) }
            let toNextStart = utf16(rest) + 1
            guard below.count >= 3 else { return Plan(offset: toNextStart, column: column) }
            let next = String(below[1])
            return Plan(offset: toNextStart + utf16(String(next.prefix(min(column, next.count)))))
        }
    }

    /// The second step of a plan with a column, read once the cursor sits
    /// at the end of the line above (`direction` < 0) or the start of the
    /// line below: the move that reaches `column` on that line.
    static func columnOffset(direction: Int, column: Int, before: String, after: String) -> Int {
        if direction < 0 {
            let line = String(before.split(separator: "\n", omittingEmptySubsequences: false).last ?? "")
            return -utf16(String(line.dropFirst(min(column, line.count))))
        }
        let line = String(after.split(separator: "\n", omittingEmptySubsequences: false).first ?? "")
        return utf16(String(line.prefix(min(column, line.count))))
    }

    private static func utf16(_ text: String) -> Int { text.utf16.count }
}

// MARK: - Selecting From the Keyboard

/// A selection the keyboard keeps itself. iOS gives a keyboard no way to
/// select text in the app, so select marks where the cursor was (the
/// anchor), then adds up every move the keyboard makes. The text between the
/// anchor and the cursor is what copy, cut and delete act on. The app shows
/// only its cursor, not a highlight.
struct KeyboardSelection: Equatable {
    /// UTF-16 units from the anchor to the cursor: positive when the cursor
    /// is past the anchor.
    private(set) var moved = 0

    mutating func cursorMoved(by offset: Int) {
        moved += offset
    }

    /// The selected text, read from the text around the cursor; nil when it
    /// reaches past what iOS handed over.
    func text(before: String, after: String) -> String? {
        if moved == 0 { return "" }
        if moved > 0 {
            return Self.take(moved, from: Array(before.reversed())).map { String($0.reversed()) }
        }
        return Self.take(-moved, from: Array(after)).map { String($0) }
    }

    /// How to remove the selection: move the cursor to its far end by
    /// `offset`, then delete `deletes` characters backward.
    func removal(before: String, after: String) -> (offset: Int, deletes: Int)? {
        guard let text = text(before: before, after: after), !text.isEmpty else { return nil }
        return (moved > 0 ? 0 : -moved, text.count)
    }

    /// The first characters of `characters` that add up to `units` UTF-16
    /// units, or nil when there aren't enough.
    private static func take(_ units: Int, from characters: [Character]) -> [Character]? {
        var count = 0
        var taken: [Character] = []
        for character in characters {
            guard count < units else { break }
            taken.append(character)
            count += character.utf16.count
        }
        return count >= units ? taken : nil
    }
}
