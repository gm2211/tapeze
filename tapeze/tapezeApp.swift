import SwiftUI

@main
struct TapezeApp: App {
    @State private var isShowingMicReady = false
    /// Changes on every mic-key launch so an open card starts the mic again.
    @State private var micLaunch = UUID()
    @State private var isEditingToolColumn = false

    var body: some Scene {
        WindowGroup {
            ContentView(isEditingToolColumn: $isEditingToolColumn)
                .onOpenURL { url in
                    if url == ToolColumnConfig.settingsURL {
                        isEditingToolColumn = true
                        return
                    }
                    if url == ToolColumnConfig.appSettingsURL {
                        // The settings are the app's main screen: clear
                        // anything covering it.
                        isEditingToolColumn = false
                        isShowingMicReady = false
                        return
                    }
                    guard DictationBridge.isDictateURL(url) else { return }
                    micLaunch = UUID()
                    isShowingMicReady = true
                }
                .task {
                    // The keyboard dictates with iOS 26's newer speech model
                    // once it's on the phone; fetch it ahead of time.
                    await SpeechModel.installIfNeeded()
                }
                .fullScreenCover(isPresented: $isShowingMicReady) {
                    MicReadyView(launch: micLaunch) { isShowingMicReady = false }
                }
        }
    }
}
