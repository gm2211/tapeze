import AVFoundation
import Speech
import UIKit
import WebKit

/// Dictation that runs entirely inside the keyboard, with no trip to the app.
///
/// A keyboard extension's own audio engine gets shut off by the host app, so
/// the microphone is read through `getUserMedia` in a hidden web view instead:
/// WebKit records in its own processes and hands 16 kHz PCM back here.
///
/// Recognition uses iOS 26's `SpeechAnalyzer` + `SpeechTranscriber` when its
/// model is installed for the current language: it's Apple's newer model and
/// much closer to system dictation than `SFSpeechRecognizer`'s on-device
/// model. Otherwise it falls back to `SFSpeechRecognizer`.
///
/// The web-view capture follows stephancill/ios-keyboard-dictation (MIT).
@MainActor
final class InKeyboardDictation {
    enum Unavailable {
        /// Full Access, the mic, or speech recognition isn't allowed yet. The
        /// app can ask for them.
        case needsPermission
        /// Recognition or capture isn't possible right now.
        case notNow
    }

    /// The whole text for the current session so far.
    var onTranscript: ((String) -> Void)?
    /// Input loudness, 0...1.
    var onLevel: ((Float) -> Void)?
    /// The mic is open and audio is flowing.
    var onStarted: (() -> Void)?
    /// The session ended. `failure` is set when no audio ever arrived (or
    /// nothing could be recognized), and says why, so the caller can show it
    /// and offer another way of dictating.
    var onEnded: ((_ failure: String?) -> Void)?

    private let capture = WebAudioCapture()
    private var engine: SpeechEngine?
    private var hasAudio = false
    /// Why capture or recognition stopped, if it wasn't asked to.
    private var endReason: String?
    private var transcript = ""
    private(set) var isActive = false
    /// Set once the iOS 26 transcriber is known to work for this language.
    private var analyzerReady = false
    private let audioFormat = AVAudioFormat(
        commonFormat: .pcmFormatInt16,
        sampleRate: WebAudioCapture.sampleRate,
        channels: 1,
        interleaved: true
    )!

    init() {
        capture.onStarted = { [weak self] in self?.captureStarted() }
        capture.onAudio = { [weak self] data, rms in self?.append(data, rms: rms) }
        capture.onEnded = { [weak self] reason in self?.captureEnded(reason: reason) }
    }

    private var speechModelCheckStarted = false

    /// Finds out whether iOS 26's speech model is on the phone, a moment
    /// after the keyboard is up and off the main thread.
    ///
    /// This used to run in `init`, on the main actor, while the keyboard was
    /// still launching, and asked iOS to download the model when it was
    /// missing. Those Speech and asset calls talk to system daemons; when
    /// they were slow (a model update pending, say) the keyboard's launch
    /// waited on them and iOS swapped in its own keyboard. The app already
    /// downloads the model when it opens, so the keyboard only checks.
    func checkSpeechModelSoon() {
        guard #available(iOS 26.0, *), !speechModelCheckStarted else { return }
        speechModelCheckStarted = true
        Task(priority: .utility) { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard self != nil else { return }
            // SpeechModel is not main-actor code, so its daemon calls run
            // off the main thread while this waits.
            let ready = await SpeechModel.isInstalled()
            self?.analyzerReady = ready
        }
    }

    /// Puts the hidden web view in the keyboard's view tree. WebKit only
    /// captures from a web view that's in a window.
    func attach(to view: UIView) {
        capture.attach(to: view)
    }

    /// Why dictating here can't start right now, or nil if it can.
    ///
    /// Only clear refusals count. An extension can report the mic and Speech
    /// permissions as undetermined even after the app was granted them, so
    /// anything short of an explicit "no" is left for the real attempt to
    /// settle (build 75 hopped to the app on those false negatives).
    func unavailableReason(hasFullAccess: Bool) -> Unavailable? {
        guard hasFullAccess else { return .needsPermission }
        switch SFSpeechRecognizer.authorizationStatus() {
        case .denied, .restricted: return .needsPermission
        default: break
        }
        if AVAudioSession.sharedInstance().recordPermission == .denied { return .needsPermission }
        return nil
    }

    /// The permissions as this keyboard sees them, for the error message.
    static var permissionSummary: String {
        let mic: String
        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted: mic = "granted"
        case .denied: mic = "denied"
        default: mic = "undetermined"
        }
        let speech: String
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: speech = "authorized"
        case .denied: speech = "denied"
        case .restricted: speech = "restricted"
        default: speech = "undetermined"
        }
        return "mic \(mic), speech \(speech)"
    }

    func start() {
        guard !isActive else { return }
        isActive = true
        hasAudio = false
        endReason = nil
        guard startEngine() else {
            isActive = false
            onEnded?("speech: recognition isn't available for this language")
            return
        }
        capture.start()
    }

    /// Keeps everything heard so far and starts a fresh phrase for what
    /// comes next, with the mic left on. Used when you type mid-dictation:
    /// the typed text sits after the earlier words, and new speech goes
    /// after it instead of rewriting what came before.
    func commitAndContinue() {
        guard isActive, let old = engine else { return }
        // Its later results are ignored: they no longer match `engine`.
        old.finish()
        if !startEngine() { end() }
    }

    /// Starts a recognizer for the next phrase. Audio keeps flowing to
    /// whichever engine is current.
    private func startEngine() -> Bool {
        let engine: SpeechEngine
        if #available(iOS 26.0, *), analyzerReady {
            engine = AnalyzerEngine()
        } else if let legacy = LegacyEngine() {
            engine = legacy
        } else {
            return false
        }
        self.engine = engine
        transcript = ""
        engine.start(
            onText: { [weak self, weak engine] text in
                guard let self, let engine, self.engine === engine else { return }
                self.transcript = text
                self.onTranscript?(text)
            },
            onFinished: { [weak self, weak engine] failure in
                guard let self, let engine, self.engine === engine else { return }
                if let failure, self.transcript.isEmpty { self.endReason = failure }
                if failure != nil, engine is AnalyzerEngineMarker {
                    // Don't keep trying a transcriber that failed; the next
                    // session uses SFSpeechRecognizer.
                    self.analyzerReady = false
                }
                self.end()
            }
        )
        return true
    }

    /// Stops listening and keeps what was heard.
    func stop() {
        guard isActive else { return }
        engine?.finish()
        capture.stop()
        end()
    }

    /// Stops listening and throws the text away.
    func cancel() {
        guard isActive else { return }
        engine?.cancel()
        capture.stop()
        end()
    }

    func tearDown() {
        cancel()
        capture.tearDown()
    }

    /// Frees the capture web view while not dictating, e.g. when the
    /// keyboard goes off screen or memory runs low.
    func releaseIdleResources() {
        guard !isActive else { return }
        capture.release()
    }

    // MARK: Private

    private func captureStarted() {
        onStarted?()
    }

    private func append(_ data: Data, rms: Float) {
        guard isActive else { return }
        let frames = AVAudioFrameCount(data.count / 2)
        guard frames > 0,
              let engine,
              let buffer = AVAudioPCMBuffer(pcmFormat: audioFormat, frameCapacity: frames),
              let channel = buffer.int16ChannelData?[0]
        else { return }
        buffer.frameLength = frames
        data.withUnsafeBytes { raw in
            guard let base = raw.bindMemory(to: Int16.self).baseAddress else { return }
            channel.update(from: base, count: Int(frames))
        }
        engine.append(buffer)
        hasAudio = true
        onLevel?(Self.level(rms: rms))
    }

    private func captureEnded(reason: String) {
        // Interrupted (a call, Siri, another app's audio) or stopped: finish
        // with what we have rather than lose it.
        guard isActive else { return }
        if endReason == nil { endReason = "mic: \(reason)" }
        engine?.finish()
        end()
    }

    private func end() {
        guard isActive else { return }
        isActive = false
        var failure: String?
        if !hasAudio {
            failure = endReason ?? "mic: no audio arrived"
        } else if transcript.isEmpty, let endReason, endReason.hasPrefix("speech") {
            failure = endReason
        }
        capture.stop()
        engine = nil
        onEnded?(failure)
    }

    /// Speech sits around -40...-10 dBFS; map that range onto 0...1, the same
    /// way the app does.
    private static func level(rms: Float) -> Float {
        let decibels = 20 * log10(max(rms, 0.000_01))
        return min(max((decibels + 50) / 40, 0), 1)
    }
}

// MARK: - Speech engines

/// Turns PCM buffers into text for one session.
@MainActor
private protocol SpeechEngine: AnyObject {
    /// `onText` gets the whole session's text each time it changes.
    /// `onFinished` is called once if recognition ends by itself, with an
    /// error description if it failed.
    func start(onText: @escaping (String) -> Void, onFinished: @escaping (String?) -> Void)
    func append(_ buffer: AVAudioPCMBuffer)
    /// No more audio; keep the text.
    func finish()
    /// Throw it away.
    func cancel()
}

/// Lets non-availability-gated code ask "is this the iOS 26 engine?".
private protocol AnalyzerEngineMarker {}

private func describe(_ error: Error) -> String {
    let ns = error as NSError
    return "speech: \(ns.domain) \(ns.code) \(error.localizedDescription)"
}

/// `SFSpeechRecognizer`, for iOS before 26 or when the newer model isn't
/// installed. The on-device recognizer restarts its transcript after a pause,
/// so `TranscriptAccumulator` keeps what came before instead of letting the
/// new phrase replace it.
@MainActor
private final class LegacyEngine: SpeechEngine {
    private let recognizer: SFSpeechRecognizer
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var accumulator = TranscriptAccumulator()

    init?() {
        guard let recognizer = SFSpeechRecognizer() else { return nil }
        self.recognizer = recognizer
    }

    func start(onText: @escaping (String) -> Void, onFinished: @escaping (String?) -> Void) {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        if recognizer.supportsOnDeviceRecognition {
            // Keeps speech on the phone, and lifts the one-minute server limit.
            request.requiresOnDeviceRecognition = true
        }
        self.request = request
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let utteranceEnded = result?.speechRecognitionMetadata != nil
            let isFinal = result?.isFinal == true
            let failure = error.map(describe)
            Task { @MainActor in
                guard let self, self.request === request else { return }
                if let text {
                    self.accumulator.update(partial: text, utteranceEnded: utteranceEnded)
                    onText(self.accumulator.text)
                }
                if isFinal || failure != nil {
                    self.request = nil
                    onFinished(failure)
                }
            }
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        request?.append(buffer)
    }

    func finish() {
        request?.endAudio()
        request = nil
    }

    func cancel() {
        task?.cancel()
        request = nil
    }
}

/// iOS 26's `SpeechAnalyzer` with a `SpeechTranscriber`: Apple's newer
/// on-device model, built for long-form dictation. Final results arrive one
/// stretch of speech at a time and are appended, with the latest volatile
/// (in-progress) result after them.
@available(iOS 26.0, *)
@MainActor
private final class AnalyzerEngine: SpeechEngine, AnalyzerEngineMarker {
    private var analyzer: SpeechAnalyzer?
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var resultsTask: Task<Void, Never>?
    private var converter: AVAudioConverter?
    private var targetFormat: AVAudioFormat?
    /// Audio that arrived before the analyzer said which format it wants.
    private var pending: [AVAudioPCMBuffer] = []
    private var finalized = ""
    private var volatile = ""
    private var isDone = false

    func start(onText: @escaping (String) -> Void, onFinished: @escaping (String?) -> Void) {
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        input = continuation
        resultsTask = Task { @MainActor [weak self] in
            guard let locale = await SpeechModel.locale() else {
                self?.fail("speech: no transcriber for \(Locale.current.identifier)", onFinished)
                return
            }
            let transcriber = SpeechModel.makeTranscriber(locale: locale)
            let analyzer = SpeechAnalyzer(modules: [transcriber])
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
                self?.fail("speech: no audio format for the transcriber", onFinished)
                return
            }
            guard let self, !self.isDone else { return }
            self.analyzer = analyzer
            self.targetFormat = format
            let pending = self.pending
            self.pending = []
            pending.forEach { self.feed($0) }
            do {
                try await analyzer.start(inputSequence: stream)
                for try await result in transcriber.results {
                    let text = String(result.text.characters).trimmingCharacters(in: .whitespaces)
                    if result.isFinal {
                        self.finalized = TranscriptAccumulator.join(self.finalized, text)
                        self.volatile = ""
                    } else {
                        self.volatile = text
                    }
                    if !self.isDone {
                        onText(TranscriptAccumulator.join(self.finalized, self.volatile))
                    }
                }
            } catch {
                if !self.isDone { self.fail(describe(error), onFinished) }
            }
        }
    }

    private func fail(_ reason: String, _ onFinished: (String?) -> Void) {
        guard !isDone else { return }
        isDone = true
        input?.finish()
        onFinished(reason)
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard !isDone else { return }
        if targetFormat == nil {
            pending.append(buffer)
        } else {
            feed(buffer)
        }
    }

    private func feed(_ buffer: AVAudioPCMBuffer) {
        guard let targetFormat, let converted = convert(buffer, to: targetFormat) else { return }
        input?.yield(AnalyzerInput(buffer: converted))
    }

    private func convert(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        if buffer.format == format { return buffer }
        if converter == nil || converter?.outputFormat != format {
            converter = AVAudioConverter(from: buffer.format, to: format)
        }
        guard let converter else { return nil }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var consumed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        return error == nil ? output : nil
    }

    func finish() {
        guard !isDone else { return }
        isDone = true
        input?.finish()
        let analyzer = analyzer
        Task { try? await analyzer?.finalizeAndFinishThroughEndOfInput() }
    }

    func cancel() {
        guard !isDone else { return }
        isDone = true
        input?.finish()
        resultsTask?.cancel()
        let analyzer = analyzer
        Task { await analyzer?.cancelAndFinishNow() }
    }
}

/// Reads the microphone through `getUserMedia` in a hidden `WKWebView`. WebKit
/// records in its own processes, which the host app can't shut off the way it
/// does a keyboard's `AVAudioEngine`. Emits 16 kHz mono Int16 PCM.
///
/// Adapted from WebAudioCapture in stephancill/ios-keyboard-dictation,
/// Copyright (c) 2026 Stephan Cilliers, MIT License.
@MainActor
final class WebAudioCapture: NSObject {
    static let sampleRate: Double = 16_000
    private static let baseURL = URL(string: "https://tapeze-dictation.invalid/")

    var onStarted: (() -> Void)?
    var onAudio: ((Data, Float) -> Void)?
    var onEnded: ((String) -> Void)?

    private(set) var isReady = false
    private(set) var isCapturing = false
    /// Created on the first mic tap, not when the keyboard loads: a web view
    /// costs the keyboard's tight memory budget and starts a WebKit process,
    /// and most keyboard launches never dictate. Released again when the
    /// keyboard goes away.
    private var webView: WKWebView?
    private weak var host: UIView?
    /// A start asked for before the page finished loading.
    private var startWhenReady = false
    private var readyTimeout: Timer?
    private var heartbeat: Timer?
    /// How long a first tap waits for the page before giving up, so the
    /// keyboard can fall back to the app's mic.
    private static let loadTimeout: TimeInterval = 4

    /// Remembers where the web view goes once it is needed. WebKit only
    /// captures from a web view that's in a window.
    func attach(to view: UIView) {
        host = view
    }

    func start() {
        guard !isCapturing, !startWhenReady else { return }
        if isReady, webView != nil {
            begin()
            return
        }
        guard loadIfNeeded() else {
            onEnded?("not ready")
            return
        }
        startWhenReady = true
        readyTimeout?.invalidate()
        readyTimeout = Timer.scheduledTimer(withTimeInterval: Self.loadTimeout, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.startWhenReady else { return }
                self.startWhenReady = false
                self.release()
                self.onEnded?("not ready")
            }
        }
    }

    private func begin() {
        guard let webView else { return }
        isCapturing = true
        heartbeat = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.webView?.evaluateJavaScript("captureHeartbeat(); 0") }
        }
        webView.evaluateJavaScript("startCapture(); 0") { [weak self] _, error in
            if let error {
                Task { @MainActor in self?.finish(reason: "start failed: \(error.localizedDescription)") }
            }
        }
    }

    /// Builds the web view and loads the capture page, if not done yet.
    private func loadIfNeeded() -> Bool {
        if webView != nil { return true }
        guard let host else { return false }
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(WeakMessageHandler(self), name: "capture")
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
        webView.uiDelegate = self
        webView.navigationDelegate = self
        webView.alpha = 0.01
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.isUserInteractionEnabled = false
        webView.accessibilityElementsHidden = true
        host.addSubview(webView)
        host.sendSubviewToBack(webView)
        self.webView = webView
        isReady = false
        // An https base URL makes a secure context, which getUserMedia needs.
        webView.loadHTMLString(Self.page, baseURL: Self.baseURL)
        return true
    }

    func stop() {
        if startWhenReady {
            startWhenReady = false
            readyTimeout?.invalidate()
            readyTimeout = nil
        }
        guard isCapturing else { return }
        webView?.evaluateJavaScript("stopCapture(); 0")
        finish(reason: "stopped")
    }

    /// Stops any capture and frees the web view. The next start loads it again.
    func release() {
        stop()
        guard let webView else { return }
        webView.stopLoading()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "capture")
        webView.removeFromSuperview()
        self.webView = nil
        isReady = false
    }

    func tearDown() {
        release()
    }

    private func finish(reason: String) {
        heartbeat?.invalidate()
        heartbeat = nil
        guard isCapturing else { return }
        isCapturing = false
        onEnded?(reason)
    }

    fileprivate func handle(_ body: Any) {
        guard let message = body as? [String: Any], let type = message["type"] as? String else { return }
        switch type {
        case "ready":
            isReady = true
            readyTimeout?.invalidate()
            readyTimeout = nil
            if startWhenReady {
                startWhenReady = false
                begin()
            }
        case "started":
            onStarted?()
        case "audio":
            guard isCapturing,
                  let base64 = message["data"] as? String,
                  let data = Data(base64Encoded: base64) else { return }
            onAudio?(data, (message["rms"] as? NSNumber)?.floatValue ?? 0)
        case "interrupted", "failed":
            finish(reason: "\(type): \(message["reason"] as? String ?? "unknown")")
        default:
            break
        }
    }

    private static let page = """
    <!doctype html><html><body><script>
    const targetRate = \(Int(sampleRate));
    const post = message => window.webkit.messageHandlers.capture.postMessage(message);
    const encode = samples => {
      const bytes = new Uint8Array(samples.buffer, 0, samples.length * 2);
      let binary = '';
      for (let i = 0; i < bytes.length; i += 0x8000) binary += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
      return btoa(binary);
    };
    let lastHeartbeat = performance.now();
    window.captureHeartbeat = () => { lastHeartbeat = performance.now(); };
    let stopCapture = () => {};
    window.stopCapture = () => stopCapture();
    window.startCapture = async () => {
      let stopping = false, stream, context, source, processor, sink, watchdog;
      const audioSession = navigator.audioSession;
      const previousType = audioSession?.type ?? 'auto';
      const cleanup = () => {
        if (stopping) return;
        stopping = true;
        clearInterval(watchdog);
        if (processor) { processor.onaudioprocess = null; processor.disconnect(); }
        source?.disconnect();
        sink?.disconnect();
        stream?.getTracks().forEach(track => track.stop());
        context?.close().catch(() => {});
        try { if (audioSession) audioSession.type = previousType; } catch (_) {}
      };
      const interrupted = reason => { if (!stopping) { cleanup(); post({ type: 'interrupted', reason }); } };
      stopCapture = cleanup;
      try {
        try { if (audioSession) audioSession.type = 'play-and-record'; } catch (_) {}
        stream = await navigator.mediaDevices.getUserMedia({
          audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true },
        });
        if (stopping) { stream.getTracks().forEach(track => track.stop()); return; }
        const track = stream.getAudioTracks()[0];
        track.onended = () => interrupted('track-ended');
        // Create the AudioContext only now: making one early can take audio focus.
        context = new AudioContext({ latencyHint: 'interactive' });
        await context.resume();
        processor = context.createScriptProcessor(1024, 1, 1);
        sink = context.createGain();
        sink.gain.value = 0;
        processor.connect(sink);
        sink.connect(context.destination);
        source = context.createMediaStreamSource(stream);
        source.connect(processor);
        context.onstatechange = () => { if (context.state !== 'running') interrupted('context-' + context.state); };
        if (audioSession) audioSession.onstatechange = () => { if (audioSession.state === 'interrupted') interrupted('audio-session-interrupted'); };
        lastHeartbeat = performance.now();
        // If the keyboard goes away without saying so, let go of the mic.
        watchdog = setInterval(() => { if (performance.now() - lastHeartbeat > 3000) interrupted('native-heartbeat-expired'); }, 500);
        const step = context.sampleRate / targetRate;
        let position = 0, sum = 0, count = 0;
        processor.onaudioprocess = event => {
          const input = event.inputBuffer.getChannelData(0);
          const output = new Int16Array(Math.ceil(input.length / step) + 1);
          let written = 0, energy = 0;
          for (const sample of input) {
            energy += sample * sample; sum += sample; count += 1; position += 1;
            if (position >= step) {
              position -= step;
              output[written++] = Math.max(-1, Math.min(1, sum / count)) * 32767;
              sum = 0; count = 0;
            }
          }
          if (written > 0) post({ type: 'audio', data: encode(output.subarray(0, written)), rms: Math.sqrt(energy / input.length) });
        };
        post({ type: 'started', sampleRate: context.sampleRate });
      } catch (error) {
        if (stopping) return;
        cleanup();
        post({ type: 'failed', reason: error.name + ': ' + error.message });
      }
    };
    post({ type: 'ready' });
    </script></body></html>
    """
}

extension WebAudioCapture: WKUIDelegate, WKNavigationDelegate {
    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping (WKPermissionDecision) -> Void
    ) {
        // The system mic permission still applies; this only skips WebKit's
        // own per-site prompt for our local page.
        decisionHandler(type == .microphone ? .grant : .deny)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // Don't reload straight away: if iOS killed WebKit for memory, a
        // reload would only start it again. The next mic tap loads it.
        let waitingToStart = startWhenReady
        release()
        finish(reason: "web content process terminated")
        if waitingToStart { onEnded?("not ready") }
    }
}

/// Breaks the retain cycle between `WKUserContentController` and its handler.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WebAudioCapture?
    init(_ target: WebAudioCapture) { self.target = target }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        // WebKit calls script message handlers on the main thread, in order;
        // keeping that order matters for the audio chunks.
        MainActor.assumeIsolated { target?.handle(message.body) }
    }
}
