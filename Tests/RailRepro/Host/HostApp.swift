import SwiftUI
import WebKit

/// A field to type into, for apps the simulator does not have (Notes,
/// Reminders) and for how iOS shows apps that are not built for a screen.
@main
struct HostApp: App {
    var body: some Scene {
        WindowGroup { HostView() }
    }
}

struct HostView: View {
    @State private var text = "hello there this is some text to delete "
    @State private var line = ""
    @State private var size = CGSize.zero

    var body: some View {
        VStack(spacing: 12) {
            Text("window \(Int(size.width))x\(Int(size.height)) screen \(Int(UIScreen.main.bounds.width))x\(Int(UIScreen.main.bounds.height))")
                .accessibilityIdentifier("sizes")
            TextField("line", text: $line).textFieldStyle(.roundedBorder).accessibilityIdentifier("line")
            TextEditor(text: $text).frame(height: 90).border(.gray).accessibilityIdentifier("editor")
            WebField().frame(height: 60)
            Spacer()
        }
        .padding()
        .background(GeometryReader { g in
            Color.clear.onAppear { size = g.size }.onChange(of: g.size) { size = $0 }
        })
    }
}

struct WebField: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        let web = WKWebView()
        web.loadHTMLString("<meta name=viewport content='width=device-width'><input aria-label='webfield' style='font-size:20px;width:90%' value='web'>", baseURL: nil)
        return web
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
