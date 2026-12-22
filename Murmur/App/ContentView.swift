import SwiftUI

struct ContentView: View {
    @State private var question = ""
    @State private var isAsking = false
    @State private var errorText: String?
    @State private var hasKey = Keychain.hasAPIKey
    @FocusState private var composerFocused: Bool

    @AppStorage(AppSettings.Keys.engine) private var engine = AppSettings.Engine.claudeApp.rawValue
    @AppStorage(AppSettings.Keys.bridgeShortcut) private var bridgeShortcut = "Murmur"
    @Environment(\.openURL) private var openURL

    private var router = ComposerRouter.shared
    private var store = ConversationStore.shared

    @State private var macConnected = MacBridge.isConnected
    @State private var connectMessage: String?

    private var usesMac: Bool { engine == AppSettings.Engine.mac.rawValue }
    private var usesClaudeApp: Bool { engine == AppSettings.Engine.claudeApp.rawValue }

    var body: some View {
        NavigationStack {
            List {
                if usesMac {
                    if macConnected {
                        Section {
                            Button(action: talk) {
                                Label(isAsking ? "מקשיב…" : "דבר עם Claude", systemImage: "mic.fill")
                                    .font(.title3.bold())
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)
                            .disabled(isAsking)
                        } footer: {
                            Text("Claude רץ על ה-Mac שלך, על המנוי, וזוכר את כל השיחה. בכפתור הפעולה: הגדרות ← כפתור הפעולה ← קיצור ← Murmur ← Talk to Claude.")
                        }
                    } else {
                        Section {
                            MacSteps()
                            Button("הדבק חיבור מה-Mac") { pasteConnection() }
                                .font(.headline)
                        } header: {
                            Text("חיבור ל-Mac (פעם אחת)")
                        } footer: {
                            if let connectMessage { Text(connectMessage) }
                        }
                    }
                } else if usesClaudeApp {
                    Section {
                        DisclosureGroup("חיבור לאפליקציית Claude (פעם אחת)") {
                            SetupSteps(shortcutName: shortcutName)
                            Button("פתח את אפליקציית קיצורים") {
                                openURL(URL(string: "shortcuts://create-shortcut")!)
                            }
                        }
                        DisclosureGroup("שליטה בטלפון דרך Claude") {
                            CommandSteps()
                            Button("פתח את אפליקציית קיצורים") {
                                openURL(URL(string: "shortcuts://create-shortcut")!)
                            }
                        }
                    } footer: {
                        Text("Claude עונה דרך האפליקציה הרשמית, על המנוי שלך. Murmur מציג את התשובה ב-Dynamic Island, ומבצע רק פעולות מהרשימה שלך.")
                    }
                } else if !hasKey {
                    Section {
                        NavigationLink("הגדר מפתח API כדי להתחיל") { SettingsView(onKeyChange: refreshKey) }
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    TextField("שאל את Claude… (אפשר מכל מקלדת, גם קריאת שפתיים)",
                              text: $question, axis: .vertical)
                        .lineLimit(2...6)
                        .focused($composerFocused)
                        .submitLabel(.send)
                        .onSubmit(send)
                    Button(action: send) {
                        HStack {
                            if isAsking { ProgressView() }
                            Text(isAsking ? "Claude חושב…" : "שלח")
                        }
                    }
                    .disabled(isAsking || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if let errorText {
                        Text(errorText).foregroundStyle(.red).font(.footnote)
                    }
                }

                if !store.turns.isEmpty {
                    Section("שיחה") {
                        ForEach(store.turns.reversed()) { turn in
                            VStack(alignment: .leading, spacing: 6) {
                                if !turn.question.isEmpty {
                                    Text(turn.question).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Text(turn.answer).textSelection(.enabled)
                            }
                            .padding(.vertical, 4)
                        }
                        Button("שיחה חדשה") { store.startNewConversation() }
                        Button("נקה היסטוריה", role: .destructive) { store.clear() }
                    }
                }
            }
            .navigationTitle("Murmur")
            .toolbar {
                NavigationLink { SettingsView(onKeyChange: refreshKey) } label: {
                    Image(systemName: "gearshape")
                }
            }
        }
        .onChange(of: router.focusRequest) { composerFocused = true }
        .onChange(of: router.pendingQuestion) {
            guard let pending = router.pendingQuestion else { return }
            router.pendingQuestion = nil
            question = pending
            send()
        }
        .onAppear { if router.focusRequest > 0 { composerFocused = true } }
        .onChange(of: router.connectResult) {
            guard let ok = router.connectResult else { return }
            router.connectResult = nil
            connected(ok)
        }
        .task {
            await MacEngine.collectPending()
            macConnected = MacBridge.isConnected
        }
    }

    private var shortcutName: String {
        let name = bridgeShortcut.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Murmur" : name
    }

    private func refreshKey() {
        hasKey = Keychain.hasAPIKey
        macConnected = MacBridge.isConnected
    }

    /// The link install.sh copies on the Mac reaches the phone through Universal Clipboard.
    private func pasteConnection() {
        connected(MacBridge.connect(link: UIPasteboard.general.string ?? ""))
    }

    private func connected(_ ok: Bool) {
        macConnected = MacBridge.isConnected
        if ok { engine = AppSettings.Engine.mac.rawValue }
        connectMessage = ok ? nil : "לא נמצא חיבור בהעתקה. הרץ שוב את ההתקנה ב-Mac, והדבק תוך דקה."
    }

    private func talk() {
        guard !isAsking else { return }
        errorText = nil
        isAsking = true
        Task {
            if !VoiceListener.isAllowed { _ = await VoiceListener.requestPermission() }
            do {
                _ = try await MacEngine.listenAndAsk()
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? "משהו השתבש."
            }
            isAsking = false
        }
    }

    private func sendThroughMac(_ text: String) {
        isAsking = true
        Task {
            do {
                _ = try await MacEngine.ask(text)
                question = ""
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? "משהו השתבש."
            }
            isAsking = false
        }
    }

    private func send() {
        guard !isAsking, let text = try? InputGuard.clean(question) else { return }
        errorText = nil
        if usesMac {
            sendThroughMac(text)
        } else if usesClaudeApp {
            sendThroughClaudeApp(text)
        } else {
            sendThroughAPI(text)
        }
    }

    /// Hands the question to the bridge Shortcut, which asks the Claude app and
    /// sends the answer back to the Dynamic Island.
    private func sendThroughClaudeApp(_ text: String) {
        var parts = URLComponents(string: "shortcuts://run-shortcut")!
        parts.queryItems = [URLQueryItem(name: "name", value: shortcutName),
                            URLQueryItem(name: "input", value: "text"),
                            URLQueryItem(name: "text", value: text)]
        guard let url = parts.url else { return }
        openURL(url) { accepted in
            if accepted {
                question = ""
            } else {
                errorText = "לא הצלחתי לפתוח את הקיצור \"\(shortcutName)\". בדוק שהוא קיים בשם הזה."
            }
        }
    }

    private func sendThroughAPI(_ text: String) {
        isAsking = true
        Task {
            do {
                _ = try await AskEngine.shared.ask(text)
                question = ""
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? "משהו השתבש."
            }
            isAsking = false
        }
    }
}

/// The Shortcut recipe, shown in the app so it can be followed step by step.
private struct SetupSteps: View {
    let shortcutName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            step(1, "באפליקציית קיצורים צור קיצור חדש בשם \"\(shortcutName)\".")
            step(2, "לחץ על ⓘ ← הפעל \"הצג בגיליון שיתוף\". למעלה בקיצור, ליד \"אם אין קלט\", בחר \"בקש\" ← טקסט.")
            step(3, "הוסף פעולה: חפש Murmur ← \"Show Claude Thinking\". בשדה Question בחר \"קלט קיצור\".")
            step(4, "הוסף פעולה: חפש Claude ← \"Ask Claude\". בשדה ההודעה בחר \"קלט קיצור\".")
            step(5, "הוסף פעולה: חפש Murmur ← \"Show Claude Answer\". ב-Answer בחר את התשובה של Ask Claude, וב-Question בחר \"קלט קיצור\".")
            step(6, "הגדרות ← כפתור הפעולה ← קיצור ← \"\(shortcutName)\". או: נגישות ← מגע ← הקשה בגב.")
        }
        .font(.callout)
        .padding(.vertical, 4)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(n).").bold().foregroundStyle(.orange)
            Text(text)
        }
    }
}

/// The phone-control Shortcut recipe.
private struct CommandSteps: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            step(1, "צור קיצור חדש בשם \"Murmur Do\", עם \"הצג בגיליון שיתוף\" ו\"אם אין קלט: בקש טקסט\", כמו בקיצור הקודם.")
            step(2, "הוסף: Murmur ← \"Get Claude Command Prompt\". ב-Request בחר \"קלט קיצור\".")
            step(3, "הוסף: Murmur ← \"Show Claude Thinking\". ב-Question בחר \"קלט קיצור\".")
            step(4, "הוסף: Claude ← \"Ask Claude\". בהודעה בחר את התוצאה של Get Claude Command Prompt.")
            step(5, "הוסף: Murmur ← \"Run Claude Command\". ב-Claude's response בחר את התשובה של Ask Claude.")
            step(6, "בהגדרות של Murmur: אשר גישה לאנשי קשר, ורשום את הקיצורים ש-Claude רשאי להפעיל.")
            step(7, "שייך ל\"הקשה בגב\" (נגישות ← מגע) או אמור ל-Siri \"Murmur Do\".")
        }
        .font(.callout)
        .padding(.vertical, 4)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(n).").bold().foregroundStyle(.orange)
            Text(text)
        }
    }
}

/// Setting up the Mac, once.
private struct MacSteps: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            step(1, "ב-Mac: התקן את Claude Code והתחבר לחשבון Claude שלך.")
            step(2, "ב-Mac ובאייפון: התקן Tailscale והתחבר באותו חשבון.")
            step(3, "ב-Mac: פתח Terminal והרץ את פקודת ההתקנה של Murmur.")
            step(4, "באייפון: לחץ למטה \"הדבק חיבור מה-Mac\".")
        }
        .font(.callout)
        .padding(.vertical, 4)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(n).").bold().foregroundStyle(.orange)
            Text(text)
        }
    }
}
