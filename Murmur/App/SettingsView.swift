import SwiftUI

struct SettingsView: View {
    var onKeyChange: () -> Void = {}

    @AppStorage(AppSettings.Keys.model) private var model = ClaudeModel.opus.rawValue
    @AppStorage(AppSettings.Keys.holdSeconds) private var holdSeconds = 8.0
    @AppStorage(AppSettings.Keys.contextMinutes) private var contextMinutes = 5.0
    @AppStorage(AppSettings.Keys.allowedShortcuts) private var allowedShortcuts = ""

    @State private var keyField = ""
    @State private var keyStatus = Keychain.hasAPIKey ? "שמור ב-Keychain" : "לא הוגדר"

    var body: some View {
        Form {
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

            Section {
                Stepper("התשובה נשארת \(Int(holdSeconds)) שניות", value: $holdSeconds, in: 3...30, step: 1)
                Stepper(contextMinutes == 0 ? "כל שאלה מתחילה שיחה חדשה"
                                            : "המשך שיחה עד \(Int(contextMinutes)) דקות",
                        value: $contextMinutes, in: 0...30, step: 1)
            } header: {
                Text("Dynamic Island")
            }

            Section {
                TextEditor(text: $allowedShortcuts)
                    .frame(minHeight: 100)
                    .textInputAutocapitalization(.never)
            } header: {
                Text("קיצורים ש-Claude רשאי להפעיל")
            } footer: {
                Text("שם קיצור אחד בכל שורה, בדיוק כמו באפליקציית קיצורים. Claude יכול להפעיל רק אותם, ותמיד אחרי אישור שלך.")
            }
        }
        .navigationTitle("הגדרות")
    }
}
