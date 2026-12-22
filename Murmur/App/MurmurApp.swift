import SwiftUI
import Observation

@main
struct MurmurApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.layoutDirection, .rightToLeft)
                .onOpenURL { ComposerRouter.shared.handle($0) }
                .task {
                    await LiveActivityController.endAll()
                    await MacEngine.collectPending()
                }
        }
    }
}

/// Lets intents and URLs steer the app: focus the text box, or ask straight away.
///   murmur://compose            open with the keyboard up
///   murmur://ask?text=…         ask Claude this text (for apps that can open a link)
///   murmur://connect?url=…&token=…  connect to Murmur Bridge on your Mac
@MainActor
@Observable
final class ComposerRouter {
    static let shared = ComposerRouter()

    var focusRequest = 0          // bump to put the cursor in the text box
    var pendingQuestion: String?  // set by murmur://ask
    var connectResult: Bool?      // set by murmur://connect (the link install.sh copies)

    func focusComposer() { focusRequest += 1 }

    func handle(_ url: URL) {
        guard url.scheme == "murmur" else { return }
        switch url.host {
        case "compose":
            focusComposer()
        case "connect":
            connectResult = MacBridge.connect(link: url.absoluteString)
        case "ask":
            let text = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "text" }?.value
            if let text, let clean = try? InputGuard.clean(text) {
                pendingQuestion = clean
            } else {
                focusComposer()
            }
        default:
            break
        }
    }
}
