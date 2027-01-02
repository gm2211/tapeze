import AVFoundation
import Speech
import SwiftUI

/// Gets the keyboard ready to dictate.
///
/// The keyboard records and transcribes by itself (`InKeyboardDictation`),
/// but it can't show the system permission prompts. When the mic key finds the
/// microphone or Speech Recognition not allowed yet, it opens this card, which
/// asks for both and fetches iOS 26's speech model. The app never records.
@MainActor
final class DictationSetup: ObservableObject {
    static let shared = DictationSetup()

    enum State: Equatable {
        case checking
        case ready
        case unavailable(String)
    }

    @Published private(set) var state: State = .checking

    func prepare() async {
        state = .checking
        guard await Self.speechAuthorized() else {
            state = .unavailable("Allow Speech Recognition for Tapeze in Settings to dictate.")
            return
        }
        guard await Self.microphoneAuthorized() else {
            state = .unavailable("Allow Microphone access for Tapeze in Settings to dictate.")
            return
        }
        await SpeechModel.installIfNeeded()
        state = .ready
    }

    private static func speechAuthorized() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    private static func microphoneAuthorized() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}

/// The small card shown when the mic key opens the app.
struct MicReadyView: View {
    let launch: UUID
    let onClose: () -> Void

    @ObservedObject private var setup = DictationSetup.shared

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "mic")
                .font(.system(size: 54, weight: .light))
                .foregroundColor(isUnavailable ? .secondary : .orange)
            Text(headline)
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
            Text(detail)
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            if isUnavailable {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)
            }
            Spacer()
            Button("Close", action: onClose)
                .foregroundColor(.secondary)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .task(id: launch) {
            await setup.prepare()
        }
    }

    private var isUnavailable: Bool {
        if case .unavailable = setup.state { return true }
        return false
    }

    private var headline: String {
        switch setup.state {
        case .checking: return "Getting dictation ready…"
        case .ready: return "Dictation is ready"
        case .unavailable: return "Can't dictate yet"
        }
    }

    private var detail: String {
        switch setup.state {
        case .checking: return ""
        case .ready:
            return "Tap ◀ in the top-left corner to go back, then tap the mic key. Dictation runs right in the keyboard."
        case .unavailable(let message): return message
        }
    }
}
