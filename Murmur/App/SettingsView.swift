import Contacts
import SwiftUI

struct SettingsView: View {
    var onKeyChange: () -> Void = {}

    @AppStorage(AppSettings.Keys.model) private var model = ClaudeModel.opus.rawValue
    @AppStorage(AppSettings.Keys.holdSeconds) private var holdSeconds = 8.0
    @AppStorage(AppSettings.Keys.contextMinutes) private var contextMinutes = 5.0
    @AppStorage(AppSettings.Keys.allowedShortcuts) private var allowedShortcuts = ""
    @AppStorage(AppSettings.Keys.engine) private var engine = AppSettings.Engine.claudeApp.rawValue
    @AppStorage(AppSettings.Keys.bridgeShortcut) private var bridgeShortcut = "Murmur"
    @AppStorage(AppSettings.Keys.confirmActions) private var confirmActions = false
    @AppStorage(AppSettings.Keys.continuousChat) private var continuousChat = true

    private var usesAPI: Bool { engine == AppSettings.Engine.api.rawValue }

    @State private var contactsStatus = CNContactStore.authorizationStatus(for: .contacts)
    @State private var keyField = ""
    @State private var keyStatus = Keychain.hasAPIKey ? "שמור ב-Keychain" : "לא הוגדר"

    var body: some View {
        Form {
            Section {
                Picker("מי עונה", selection: $engine) {
                    ForEach(AppSettings.Engine.allCases) { Text($0.label).tag($0.rawValue) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("איך מדברים עם Claude")
            } footer: {
                Text(usesAPI
                     ? "Murmur פונה ישירות ל-Claude API עם המפתח שלך. משלמים לפי שימוש ב-platform.claude.com."
                     : "Murmur מעביר את השאלה לאפליקציה הרשמית של Claude דרך קיצור, והתשובה נספרת במנוי שלך. בלי מפתח API.")
            }

            if !usesAPI {
                Section {
                    TextField("Murmur", text: $bridgeShortcut)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("שם הקיצור שמחבר ל-Claude")
                } footer: {
                    Text("בדיוק כמו באפליקציית קיצורים. ההוראות לבנייה שלו במסך הראשי.")
                }
            }

            if usesAPI {
            Section {
                SecureField("sk-ant-…", text: $keyField)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                HStack {
                    Button("שמור מפתח") {
                        keyStatus = Keychain.saveAPIKey(keyField) ? "שמור ב-Keychain" : "השמירה נכשלה"
                        keyField = ""
                        onKeyChange()
                    }
                    .disabled(keyField.trimmingCharacters(in: .whitespaces).isEmpty)
                    Spacer()
                    Button("מחק", role: .destructive) {
                        Keychain.deleteAPIKey()
                        keyStatus = "לא הוגדר"
                        onKeyChange()
                    }
                }
            } header: {
                Text("מפתח Claude API")
            } footer: {
                Text("מצב: \(keyStatus). המפתח נשמר רק במכשיר הזה (Keychain), לא מסתנכרן ולא מוצג שוב. יוצרים מפתח ב-platform.claude.com.")
            }

            Section("מודל") {
                Picker("מודל", selection: $model) {
                    ForEach(ClaudeModel.allCases) { Text($0.label).tag($0.rawValue) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            }

            Section {
                Stepper("התשובה נשארת \(Int(holdSeconds)) שניות", value: $holdSeconds, in: 3...30, step: 1)
            } header: {
                Text("Dynamic Island")
            }

            Section {
                Toggle("שיחה אחת רציפה", isOn: $continuousChat)
                if !continuousChat {
                    Stepper(contextMinutes == 0 ? "כל שאלה מתחילה שיחה חדשה"
                                                : "המשך שיחה עד \(Int(contextMinutes)) דקות",
                            value: $contextMinutes, in: 0...30, step: 1)
                }
                Button("התחל שיחה חדשה") { ConversationStore.shared.startNewConversation() }
            } header: {
                Text("שיחה")
            } footer: {
                Text("Claude זוכר את 10 ההודעות האחרונות עד שתתחיל שיחה חדשה. אפשר גם להגיד ל-Siri \"שיחה חדשה ב-Murmur\".")
            }

            Section {
                switch contactsStatus {
                case .authorized, .limited:
                    Label("Murmur יכול למצוא מספרים לפי שם", systemImage: "checkmark.circle")
                case .notDetermined:
                    Button("אפשר גישה לאנשי קשר") {
                        CNContactStore().requestAccess(for: .contacts) { _, _ in
                            Task { @MainActor in contactsStatus = CNContactStore.authorizationStatus(for: .contacts) }
                        }
                    }
                default:
                    Button("הגישה חסומה. פתח הגדרות") {
                        UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
                    }
                }
            } header: {
                Text("אנשי קשר")
            } footer: {
                Text("כדי ש\"תתקשר לדנה\" יעבוד בלי מספר. Murmur קורא רק שמות ומספרי טלפון, רק כשאתה מבקש שיחה או הודעה, ולא שולח אותם לשום מקום.")
            }

            Section {
                Toggle("לשאול לפני כל פעולה", isOn: $confirmActions)
            } footer: {
                Text("כבוי: Claude מבצע מיד. גם כך, iOS שואל לפני שיחה, והודעה או מייל רק נפתחים כטיוטה שאתה שולח.")
            }

            Section {
                TextEditor(text: $allowedShortcuts)
                    .frame(minHeight: 100)
                    .textInputAutocapitalization(.never)
            } header: {
                Text("קיצורים ש-Claude רשאי להפעיל")
            } footer: {
                Text("שם קיצור אחד בכל שורה, בדיוק כמו באפליקציית קיצורים. Claude יכול להפעיל רק אותם.")
            }
        }
        .navigationTitle("הגדרות")
    }
}
