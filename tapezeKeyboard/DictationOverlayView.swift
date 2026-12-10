import SwiftUI

/// What the keyboard shows while dictating.
final class DictationOverlayModel: ObservableObject {
    @Published var isVisible = false
    @Published var transcript = "" {
        didSet { wordFades.update(to: transcript, now: Date()) }
    }
    /// When each word of `transcript` showed up, so new words fade in.
    private(set) var wordFades = WordFades()
    /// Recent input levels, oldest first, for the waveform.
    @Published var levels: [CGFloat] = Array(repeating: 0, count: DictationOverlayModel.barCount)
    @Published var isWaitingForMic = false
    /// Set when in-keyboard dictation couldn't start; says why.
    @Published var errorMessage: String?
    /// The phrase being edited in the bar, with the mic's words on hold.
    @Published var edit: DictationEditBuffer?
    /// SF Symbol for a send button, shown only when the field's own return
    /// key sends (Send, Go, Search); nil where return just adds a line.
    @Published var sendSymbol: String?

    static let barCount = 36

    func push(level: Float) {
        levels.removeFirst()
        levels.append(CGFloat(level))
    }

    func reset() {
        transcript = ""
        levels = Array(repeating: 0, count: Self.barCount)
        isWaitingForMic = false
        errorMessage = nil
        edit = nil
        sendSymbol = nil
    }
}

/// A slim strip across the top of the keyboard while dictating: discard on
/// the left, then one centred line with the newest words and a small live
/// waveform and dot, done (and send, where return sends) on the right.
/// Tapping the words pauses them in a small text box the keys edit.
/// The keys stay usable underneath; typing one keeps the mic on and the
/// next words follow what you typed.
struct DictationOverlayView: View {
    @ObservedObject var model: DictationOverlayModel
    @ObservedObject var state: KeyboardState
    /// Stop listening and keep the text.
    let onDone: () -> Void
    /// Stop listening and throw the text away.
    let onCancel: () -> Void
    /// Open the Tapeze app, to allow the microphone and Speech Recognition.
    let onOpenApp: () -> Void
    /// Pause the words and edit them in the bar.
    let onBeginEdit: () -> Void
    /// Leave the bar's editor and listen again.
    let onResume: () -> Void
    /// Move the bar editor's cursor by this many characters.
    let onMoveEditCursor: (Int) -> Void
    /// Keep the text and press return, which sends in this field.
    let onSend: () -> Void

    static let accent = Color(red: 0.76, green: 0.40, blue: 0.29)
    /// Accent text on an accent-tinted fill, readable in light and dark.
    static let resumeTint = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.88, green: 0.54, blue: 0.43, alpha: 1)
            : UIColor(red: 0.64, green: 0.31, blue: 0.21, alpha: 1)
    })
    /// How many of the newest levels the mini waveform shows.
    static let waveformBars = 10

    var body: some View {
        HStack(spacing: 8) {
            CircleButton(systemName: "xmark", label: "discard",
                         fill: Color.primary.opacity(0.10), foreground: .primary,
                         diameter: 40, action: onCancel)
            if let error = model.errorMessage {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                CircleButton(systemName: "arrow.up.forward.app", label: "open the Tapeze app",
                             fill: Self.accent, foreground: .white,
                             diameter: 40, action: onOpenApp)
            } else {
                Group {
                    if let edit = model.edit {
                        HStack(spacing: 8) {
                            EditBox(edit: edit, onMoveCursor: onMoveEditCursor)
                            Button(action: onResume) {
                                HStack(spacing: 4) {
                                    Image(systemName: "mic.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                    Text("Resume")
                                        .font(.system(size: 13, weight: .semibold))
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                                .foregroundColor(Self.resumeTint)
                                .padding(.leading, 8)
                                .padding(.trailing, 10)
                                .frame(height: 30)
                                .background(Capsule(style: .continuous).fill(Self.accent.opacity(0.18)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("keep listening")
                        }
                    } else {
                        HStack(spacing: 10) {
                            // Redrawn each frame while letters are fading
                            // in, so new words sweep in instead of popping
                            // in; idle once they're all solid. (The waveform
                            // re-runs this body often, which is what notices
                            // the fade has finished.)
                            let settled = model.wordFades.isSettled(at: Date())
                            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: model.transcript.isEmpty || settled)) { context in
                                Text(caption(at: settled ? .distantFuture : context.date))
                            }
                                .font(.system(size: 15))
                                .foregroundColor(model.transcript.isEmpty ? .secondary : .primary)
                                .lineLimit(1)
                                .truncationMode(.head)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .mask(
                                    LinearGradient(
                                        stops: [
                                            // Fade the left edge only once long words get cut there.
                                            .init(color: .black.opacity(model.transcript.count > 40 ? 0.2 : 1), location: 0),
                                            .init(color: .black, location: 0.2),
                                            .init(color: .black, location: 1),
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .contentShape(Rectangle())
                                .onTapGesture { if !model.transcript.isEmpty { onBeginEdit() } }
                                .accessibilityAddTraits(model.transcript.isEmpty ? [] : .isButton)
                                .accessibilityHint(model.transcript.isEmpty ? "" : "Pauses and lets you edit the words")
                            HStack(spacing: 8) {
                                DotWaveform(levels: Array(model.levels.suffix(Self.waveformBars)))
                                    .frame(width: CGFloat(Self.waveformBars) * 6, height: 18)
                                LiveDot(active: !model.isWaitingForMic)
                            }
                            .allowsHitTesting(false)
                        }
                    }
                }
                .padding(.horizontal, 8)
                if let sendSymbol = model.sendSymbol {
                    CircleButton(systemName: "checkmark", label: "done",
                                 fill: Color.primary.opacity(0.10), foreground: .primary,
                                 diameter: 40, action: onDone)
                    CircleButton(systemName: sendSymbol, label: "send",
                                 fill: Self.accent, foreground: .white,
                                 diameter: 40, action: onSend)
                } else {
                    CircleButton(systemName: "checkmark", label: "done",
                                 fill: Self.accent, foreground: .white,
                                 diameter: 40, action: onDone)
                }
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 52)
        .background(
            Capsule(style: .continuous)
                .fill(state.theme.commandBackground)
                .overlay(Capsule(style: .continuous).stroke(Color.primary.opacity(0.10), lineWidth: 1))
        )
        // Every theme's bar is dark, so its text, icons and tints must be
        // the light-on-dark variants even when the phone is in light mode.
        // With the system's scheme the words were dark grey on dark slate.
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func caption(at date: Date) -> AttributedString {
        if model.isWaitingForMic { return AttributedString("Starting the mic…") }
        if model.transcript.isEmpty { return AttributedString("Listening…") }
        // Solid words go in as one run; only the few letters still fading
        // get a run each, so a long caption stays cheap to rebuild per frame.
        var caption = AttributedString()
        var solid = ""
        for (index, word) in model.wordFades.words.enumerated() {
            if index > 0 { solid += " " }
            if date >= word.settled {
                solid += word.text
                continue
            }
            for (letterIndex, letter) in word.text.enumerated() {
                let opacity = word.opacity(ofLetter: letterIndex, at: date)
                if opacity >= 0.999 {
                    solid.append(letter)
                    continue
                }
                if !solid.isEmpty {
                    caption += AttributedString(solid)
                    solid = ""
                }
                var run = AttributedString(String(letter))
                run.foregroundColor = Color.primary.opacity(opacity)
                caption += run
            }
        }
        if !solid.isEmpty { caption += AttributedString(solid) }
        return caption
    }
}

/// The paused phrase as a one-line text box with a cursor. The keyboard's
/// keys edit it; dragging along it moves the cursor.
private struct EditBox: View {
    let edit: DictationEditBuffer
    let onMoveCursor: (Int) -> Void
    @State private var dragSteps = 0

    /// Points of horizontal drag per character the cursor moves.
    private static let pointsPerCharacter: CGFloat = 9

    var body: some View {
        HStack(spacing: 0) {
            Text(edit.beforeCursor)
                .lineLimit(1)
                .truncationMode(.head)
                .layoutPriority(1)
            Rectangle()
                .fill(DictationOverlayView.accent)
                .frame(width: 2, height: 18)
                .padding(.horizontal, 1)
            Text(edit.afterCursor)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .font(.system(size: 15))
        .foregroundColor(.primary)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(DictationOverlayView.accent.opacity(0.8), lineWidth: 1)
                )
        )
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { value in
                    let steps = Int(value.translation.width / Self.pointsPerCharacter)
                    if steps != dragSteps {
                        onMoveCursor(steps - dragSteps)
                        dragSteps = steps
                    }
                }
                .onEnded { _ in dragSteps = 0 }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("editing dictated text")
        .accessibilityValue(edit.text)
    }
}

/// A small accent dot that breathes while the mic is live.
private struct LiveDot: View {
    let active: Bool
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(DictationOverlayView.accent)
            .frame(width: 8, height: 8)
            .background(
                Circle()
                    .fill(DictationOverlayView.accent.opacity(0.3))
                    .scaleEffect(pulse ? 2.0 : 1.2)
                    .opacity(pulse ? 0 : 1)
            )
            .opacity(active ? 1 : 0.4)
            .frame(width: 16, height: 16)
            .onAppear {
                withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) {
                    pulse = true
                }
            }
            .allowsHitTesting(false)
    }
}

/// Quiet moments are dots; sound rises into bars. Newest on the right.
private struct DotWaveform: View {
    let levels: [CGFloat]

    var body: some View {
        GeometryReader { geo in
            let count = CGFloat(levels.count)
            let spacing: CGFloat = 3.5
            let width = max(2.5, min(4, (geo.size.width - spacing * (count - 1)) / count))
            HStack(alignment: .center, spacing: spacing) {
                ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                    let height = level < 0.12 ? width : max(width * 2.5, geo.size.height * level)
                    Capsule()
                        .fill(Color.primary.opacity(level < 0.12 ? 0.55 : 1))
                        .frame(width: width, height: height)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.linear(duration: 0.08), value: levels)
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

private struct CircleButton: View {
    let systemName: String
    let label: String
    let fill: Color
    let foreground: Color
    let diameter: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: diameter * 0.36, weight: .semibold))
                .foregroundColor(foreground)
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(fill))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
