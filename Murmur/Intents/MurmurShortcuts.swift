import AppIntents

/// Makes Murmur's actions appear in Shortcuts, Spotlight, Siri and the Action button
/// picker as soon as the app is installed, with no setup.
struct MurmurShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: TalkToMacIntent(),
            phrases: ["Talk to \(.applicationName)",
                      "דבר עם \(.applicationName)"],
            shortTitle: "Talk to Claude",
            systemImageName: "mic.fill")
        AppShortcut(
            intent: AskMacIntent(),
            phrases: ["Ask \(.applicationName) on my computer",
                      "שאל את \(.applicationName) במחשב"],
            shortTitle: "Ask on Computer",
            systemImageName: "desktopcomputer")
        AppShortcut(
            intent: AskClaudeIntent(),
            phrases: ["Ask \(.applicationName)",
                      "שאל את \(.applicationName)"],
            shortTitle: "Ask (API key)",
            systemImageName: "sparkle")
        AppShortcut(
            intent: RunCommandIntent(),
            phrases: ["Do with \(.applicationName)",
                      "תעשה עם \(.applicationName)"],
            shortTitle: "Do (API key)",
            systemImageName: "bolt")
        AppShortcut(
            intent: OpenComposerIntent(),
            phrases: ["Type to \(.applicationName)",
                      "כתוב ל-\(.applicationName)"],
            shortTitle: "Type to Claude",
            systemImageName: "keyboard")
        AppShortcut(
            intent: NewConversationIntent(),
            phrases: ["New conversation in \(.applicationName)",
                      "שיחה חדשה ב-\(.applicationName)"],
            shortTitle: "New conversation",
            systemImageName: "plus.bubble")
    }

    static let shortcutTileColor: ShortcutTileColor = .orange
}
