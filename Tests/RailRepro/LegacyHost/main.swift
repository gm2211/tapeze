import UIKit

/// Hosts that make their windows in the ways older and cross-platform apps
/// do. The launch argument picks one:
///   legacy   no scenes: the app delegate makes UIWindow(frame: UIScreen.main.bounds)
///   mainwin  scenes, but the window is made from UIScreen.main.bounds
///   overlay  the field sits in a second window above the app's own
///   sheet    the field sits in a form sheet
///   early    the keyboard is asked for before the window has been laid out
let mode = CommandLine.arguments.dropFirst().first { !$0.hasPrefix("-") } ?? "plain"

final class FieldController: UIViewController {
    let editor = UITextView()
    let label = UILabel()
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .secondarySystemBackground
        editor.text = "hello there this is some text to delete "
        editor.font = .systemFont(ofSize: 18)
        editor.accessibilityIdentifier = "editor"
        editor.autocorrectionType = .no
        for v in [label, editor] { v.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(v) }
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            editor.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 8),
            editor.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            editor.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            editor.heightAnchor.constraint(equalToConstant: 90),
        ])
        if mode == "early" { editor.becomeFirstResponder() }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.window
        label.text = "\(mode) window \(w?.bounds.size ?? .zero) screen \(w?.windowScene?.screen.bounds.size ?? .zero) main \(UIScreen.main.bounds.size)"
        label.accessibilityIdentifier = "sizes"
    }
}

final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ app: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        if Bundle.main.object(forInfoDictionaryKey: "UIApplicationSceneManifest") == nil {
            window = UIWindow(frame: UIScreen.main.bounds)
            window?.rootViewController = FieldController()
            window?.makeKeyAndVisible()
        }
        return true
    }
    func application(_ app: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = SceneDelegate.self
        return c
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    var overlay: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let w: UIWindow
        if mode == "mainwin" {
            w = UIWindow(frame: UIScreen.main.bounds)
            w.windowScene = scene
        } else {
            w = UIWindow(windowScene: scene)
        }
        let bare = mode == "overlay" || mode == "sheet"
        w.rootViewController = bare ? UIViewController() : FieldController()
        w.makeKeyAndVisible()
        window = w
        if mode == "overlay" {
            let o = UIWindow(windowScene: scene)
            o.windowLevel = .alert
            o.rootViewController = FieldController()
            o.makeKeyAndVisible()
            overlay = o
        } else if mode == "sheet" {
            let sheet = FieldController()
            sheet.modalPresentationStyle = .formSheet
            DispatchQueue.main.async { w.rootViewController?.present(sheet, animated: false) }
        }
    }
}

UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(AppDelegate.self))
