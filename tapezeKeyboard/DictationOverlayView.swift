import SwiftUI

/// What the keyboard shows while dictating.
final class DictationOverlayModel: ObservableObject {
    @Published var isVisible = false
    @Published var transcript = ""
    /// Recent input levels, oldest first, for the waveform.
    @Published var levels: [CGFloat] = Array(repeating: 0, count: DictationOverlayModel.barCount)
    @Published var isWaitingForMic = false
    /// Set when in-keyboard dictation couldn't start; says why.
    @Published var errorMessage: String?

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
    }
}

/// Dims the keyboard and shows one rounded panel: the words so far on top,
/// fading in at the end, and a row with discard, a dotted live waveform,
/// stop, and send. Tapping outside the panel also stops, so the next tap
/// gets you straight back to typing.
struct DictationOverlayView: View {
    @ObservedObject var model: DictationOverlayModel
    @ObservedObject var state: KeyboardState
    /// Stop listening and keep the text.
    let onDone: () -> Void
    /// Stop listening and throw the text away.
    let onCancel: () -> Void
    /// Stop, keep the text, and press return (sends in most chat apps).
    let onSend: () -> Void
    /// Dictate through the Tapeze app instead.
    let onOpenApp: () -> Void

    static let accent = Color(red: 0.76, green: 0.40, blue: 0.29)

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 220
            ZStack {
                state.theme.keyboardBackground.opacity(0.82)
                    .background(.ultraThinMaterial)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onDone)

                panel(compact: compact)
                    .padding(.horizontal, 10)
                    .frame(maxHeight: .infinity, alignment: .center)
            }
        }
    }

    private func panel(compact: Bool) -> some View {
        let button: CGFloat = compact ? 40 : 50
        return VStack(alignment: .leading, spacing: compact ? 10 : 18) {
            if let error = model.errorMessage {
                Text(error)
                    .font(.system(size: compact ? 13 : 15))
                    .foregroundColor(.secondary)
                    .lineLimit(4)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                caption(compact: compact)
            }

            HStack(spacing: compact ? 8 : 10) {
                CircleButton(systemName: "xmark", label: "discard",
                             fill: Color.primary.opacity(0.10), foreground: .primary,
                             diameter: button, action: onCancel)
                if model.errorMessage == nil {
                    DotWaveform(levels: model.levels)
                        .frame(height: button * 0.7)
                        .frame(maxWidth: .infinity)
                    CircleButton(systemName: "stop.fill", label: "stop",
                                 fill: Color.primary.opacity(0.10), foreground: .primary,
                                 diameter: button, action: onDone)
                    CircleButton(systemName: "arrow.up", label: "send",
                                 fill: Self.accent, foreground: .white,
                                 diameter: button, action: onSend)
                } else {
                    Spacer()
                    CircleButton(systemName: "arrow.up.forward.app", label: "dictate in the Tapeze app",
                                 fill: Self.accent, foreground: .white,
                                 diameter: button, action: onOpenApp)
                }
            }
        }
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.top, compact ? 12 : 18)
        .padding(.bottom, compact ? 10 : 12)
        .background(
            RoundedRectangle(cornerRadius: compact ? 24 : 30, style: .continuous)
                .fill(Color.primary.opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 24 : 30, style: .continuous)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                )
        )
        // Taps on the panel's empty space shouldn't fall through and stop.
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    /// One line, newest words visible, with the last few fading in.
    private func caption(compact: Bool) -> some View {
        Text(captionText)
            .font(.system(size: compact ? 18 : 21))
            .foregroundColor(.secondary)
            .lineLimit(1)
            .truncationMode(.head)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 6)
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: 0.72),
                        .init(color: .black.opacity(0.15), location: 1),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .animation(.easeOut(duration: 0.15), value: captionText)
            .allowsHitTesting(false)
    }

    private var captionText: String {
        if model.isWaitingForMic { return "Starting the mic…" }
        return model.transcript.isEmpty ? "Listening…" : model.transcript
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
