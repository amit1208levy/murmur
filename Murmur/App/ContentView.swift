import SwiftUI

struct ContentView: View {
    @State private var question = ""
    @State private var isAsking = false
    @State private var errorText: String?
    @State private var hasKey = Keychain.hasAPIKey
    @FocusState private var composerFocused: Bool

    private var router = ComposerRouter.shared
    private var store = ConversationStore.shared

    var body: some View {
        NavigationStack {
            List {
                if !hasKey {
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
                                Text(turn.question).font(.subheadline).foregroundStyle(.secondary)
                                Text(turn.answer).textSelection(.enabled)
                            }
                            .padding(.vertical, 4)
                        }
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
    }

    private func refreshKey() { hasKey = Keychain.hasAPIKey }

    private func send() {
        let text = question
        guard !isAsking, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isAsking = true
        errorText = nil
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
