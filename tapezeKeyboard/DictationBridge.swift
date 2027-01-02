import Foundation
import Speech

/// The link the keyboard's mic key opens when Tapeze can't dictate yet, so
/// the app can ask for the microphone and Speech Recognition.
///
/// Dictation itself runs entirely in the keyboard (`InKeyboardDictation`).
/// The app never records: an earlier version kept the app's mic running in
/// the background for the keyboard, which needed the `audio` background mode
/// and was rejected under App Review guideline 2.5.4.
enum DictationBridge {
    static let urlScheme = "tapeze"
    static let dictateHost = "dictate"
    static let dictateURL = URL(string: "\(urlScheme)://\(dictateHost)")!

    static func isDictateURL(_ url: URL) -> Bool {
        url.scheme == urlScheme && url.host == dictateHost
    }
}

/// iOS 26's `SpeechTranscriber` model for the device's language, which the
/// keyboard prefers over `SFSpeechRecognizer` for accuracy.
enum SpeechModel {
    @available(iOS 26.0, *)
    static func locale() async -> Locale? {
        guard SpeechTranscriber.isAvailable else { return nil }
        return await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current)
    }

    @available(iOS 26.0, *)
    static func makeTranscriber(locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            // Apple's progressiveTranscription preset, "for immediate
            // transcription of live audio". Build 112 dropped .fastResults
            // for accuracy, and words then lagged well behind speech.
            reportingOptions: [.volatileResults, .fastResults],
            attributeOptions: []
        )
    }

    /// True when the model for the current language is on the phone.
    @available(iOS 26.0, *)
    static func isInstalled() async -> Bool {
        guard let locale = await locale() else { return false }
        let id = locale.identifier(.bcp47)
        return await SpeechTranscriber.installedLocales.contains { $0.identifier(.bcp47) == id }
    }

    /// Asks iOS to download the model if it's supported but missing. Returns
    /// whether it's installed afterwards.
    @discardableResult
    static func installIfNeeded() async -> Bool {
        guard #available(iOS 26.0, *) else { return false }
        guard let locale = await locale() else { return false }
        if await isInstalled() { return true }
        let transcriber = makeTranscriber(locale: locale)
        guard let request = try? await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else {
            return await isInstalled()
        }
        try? await request.downloadAndInstall()
        return await isInstalled()
    }
}
