import ael
import ael.impl
import ael.ref

# Tapeze is a Swift iOS app with a keyboard extension. AEL does not parse
# Swift, so the Swift sources are covered by architecture.waiver in
# formal/specify.json. The components below own the sources AEL can read: the
# developer tools that drive the simulator and compose App Store screenshots.

rail_repro = ael.Component("rail_repro") {
    title = "Rail repro harness"
    statement = "Injects touches around the backspace rail on a simulator and compares them with the keyboard's touch log. It talks to the driver through files in RAILREPRO_DIR and to the simulator through simctl only."
    forbids = [
        ael.Forbid(ref.component("network")) {
            reason = "The rail repro harness works on local files and the simulator only; it never reaches the network."
        }
    ]
}

store_shots = ael.Component("store_shots") {
    title = "Store screenshot composer"
    statement = "Renders App Store story screenshots from local raw captures with a headless browser."
    forbids = [
        ael.Forbid(ref.component("network")) {
            reason = "Store screenshots are composed from local captures only; the composer never fetches from the network."
        }
    ]
}

lint_config = ael.Component("lint_config") {
    title = "Linter configuration"
    statement = "Configuration for the project's linters and the fixtures that check its project rules. The network fixture deliberately breaks the offline rule, so this component does not forbid network."
}

network = ael.Component("network") {
    title = "Network client libraries"
    statement = "HTTP and socket clients. No developer tool in this repository may import them."
    external = True
}

impl.Bind(ref.component("rail_repro")) {
    owns = [impl.glob("Tests/RailRepro/**", "Rail repro harness: driver, synthesizer and comparison script")]
}

impl.Bind(ref.component("store_shots")) {
    owns = [impl.glob("scripts/store-shots/**", "App Store story screenshot composer")]
}

impl.Bind(ref.component("lint_config")) {
    owns = [
        impl.glob("eslint.config.mjs", "ESLint flat configuration")
        impl.glob("lint/**", "ast-grep rules and the lint fixtures that must pass or fail")
    ]
}

impl.Bind(ref.component("network")) {
    packages = ["urllib", "urllib.request", "http", "http.client", "requests", "socket", "https", "node:http", "node:https", "node:net", "net", "axios", "node-fetch"]
}
