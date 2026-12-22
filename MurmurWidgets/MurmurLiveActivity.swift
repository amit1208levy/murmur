import ActivityKit
import SwiftUI
import WidgetKit

/// How Claude looks in the Dynamic Island and on the Lock Screen.
struct MurmurLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MurmurActivityAttributes.self) { context in
            // Lock Screen / banner on phones without a Dynamic Island
            HStack(alignment: .top, spacing: 12) {
                PhaseIcon(phase: context.state.phase).font(.title2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(context.attributes.question)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    Text(context.state.text).font(.body).lineLimit(4)
                }
                Spacer(minLength: 0)
            }
            .padding()
            .activityBackgroundTint(.black.opacity(0.75))
            .activitySystemActionForegroundColor(.orange)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PhaseIcon(phase: context.state.phase).font(.title2)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Claude").font(.caption).foregroundStyle(.orange)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.question)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.text)
                        .font(.callout)
                        .lineLimit(5)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                PhaseIcon(phase: context.state.phase)
            } compactTrailing: {
                switch context.state.phase {
                case .listening: Image(systemName: "waveform").foregroundStyle(.orange)
                        .symbolEffect(.variableColor.iterative, options: .repeating)
                case .thinking: Text("…").foregroundStyle(.orange)
                case .answered: Image(systemName: "checkmark").foregroundStyle(.orange)
                case .failed: Image(systemName: "exclamationmark").foregroundStyle(.red)
                }
            } minimal: {
                PhaseIcon(phase: context.state.phase)
            }
            .widgetURL(URL(string: "murmur://compose"))
            .keylineTint(.orange)
        }
    }
}

private struct PhaseIcon: View {
    let phase: MurmurActivityAttributes.Phase

    var body: some View {
        switch phase {
        case .listening:
            Image(systemName: "mic.fill").foregroundStyle(.orange)
                .symbolEffect(.pulse, options: .repeating)
        case .thinking:
            Image(systemName: "sparkle").foregroundStyle(.orange)
                .symbolEffect(.pulse, options: .repeating)
        case .answered:
            Image(systemName: "sparkle").foregroundStyle(.orange)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
        }
    }
}
