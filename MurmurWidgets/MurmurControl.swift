import AppIntents
import SwiftUI
import WidgetKit

/// A Control Center / Lock Screen button (iOS 18), which you can also put on the
/// Action button: opens Murmur with the keyboard up, ready for a lip-reading keyboard.
struct MurmurControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "murmur.compose") {
            ControlWidgetButton(action: OpenComposerIntent()) {
                Label("Claude", systemImage: "sparkle")
            }
        }
        .displayName("Type to Claude")
        .description("Opens Murmur ready to type, including with a lip-reading keyboard.")
    }
}
