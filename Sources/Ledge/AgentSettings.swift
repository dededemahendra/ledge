import AppKit
import SwiftUI
import AgentService
import LedgeSettings
import SettingsKit

/// Settings › Agents (2026-10-23): the preview strip, the switch that puts
/// Ledge's hooks into Claude Code's settings and the line saying whether it
/// is listening, then the moments the island tells.
struct AgentSettings: View {
    let settings: AppSettings
    let model: AppModel
    private var _director: State<PreviewDirector>
    private var director: PreviewDirector { _director.wrappedValue }

    init(settings: AppSettings, model: AppModel) {
        self.settings = settings
        self.model = model
        _director = State(initialValue: PreviewDirector(
            scenes: [.agentWaiting, .agentWorking, .agentFinished, .agentFailed],
            isOn: { $0.isOn(in: settings) }
        ))
    }

    var body: some View {
        Form {
            Section {
                PreviewStrip(director: director, height: PreviewStrip.shortHeight,
                             options: .init(agentRunsAsSpinner: settings.agentRunningStyle == .spinner)) { model.previewContent() }
                    .asPaneHeader()
            }
            Section {
                SettingsRow("Show Claude Code sessions",
                            detail: "Adds hooks to ~/.claude/settings.json.",
                            symbol: "asterisk") {
                    Toggle("Show Claude Code sessions", isOn: Binding(
                        get: { settings.agentsEnabled },
                        set: { settings.agentsEnabled = $0 }
                    ))
                    .labelsHidden()
                }
                SettingsRow("Show Codex sessions",
                            detail: "Adds hooks to ~/.codex/hooks.json. Type /hooks in Codex to trust them.",
                            symbol: "terminal") {
                    Toggle("Show Codex sessions", isOn: Binding(
                        get: { settings.codexEnabled },
                        set: { settings.codexEnabled = $0 }
                    ))
                    .labelsHidden()
                }
                // Switched off, hooks that would not come out stay a problem (2026-10-23).
                if settings.followsAgents || model.agentsHooksLeftBehind {
                    // Inside a timeline: the model is not observable.
                    TimelineView(.periodic(from: .now, by: 2)) { context in
                        status(model.agentsStatus, now: context.date)
                    }
                }
            } footer: {
                Text("Nothing leaves this Mac.")
            }
            Section {
                moment("Waiting for you",
                       symbol: "hand.raised.fill", \.agentWaiting, .agentWaiting)
                SettingsRow("Allow or deny from the island",
                            detail: "Claude Code only, and only asks the card can show whole.",
                            symbol: "checkmark.circle.fill", scene: .agentWaiting, director: director) {
                    Toggle("Allow or deny from the island", isOn: Binding(
                        get: { settings.agentAnswers },
                        set: { settings.agentAnswers = $0 }
                    ))
                    .labelsHidden()
                }
                moment("Working",
                       symbol: "asterisk", \.agentWorking, .agentWorking)
                SettingsRow("Working looks like",
                            symbol: "circle.dashed") {
                    Picker("Working looks like", selection: Binding(
                        get: { settings.agentRunningStyle },
                        set: { style in
                            settings.agentRunningStyle = style
                            director.switchedOn(.agentWorking)
                        }
                    )) {
                        Text("Logo").tag(AgentRunningStyle.logo)
                        Text("Spinner").tag(AgentRunningStyle.spinner)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                moment("Finished its turn",
                       symbol: "checkmark.circle.fill", \.agentFinished, .agentFinished)
                moment("Failed",
                       symbol: "exclamationmark.triangle.fill", \.agentFailed, .agentFailed)
            } header: {
                Text("Moments")
            }
            .opacity(settings.followsAgents ? 1 : 0.55)
        }
    }

    @ViewBuilder private func status(_ status: AgentMonitor.Status, now: Date) -> some View {
        switch status {
        case .off:
            EmptyView()
        case .ready(let lastHeard):
            Text(readyLine(lastHeard, now: now))
                .font(.callout)
                .foregroundStyle(.secondary)
        case .problem(let text):
            HStack {
                Text(text)
                    .font(.callout)
                    .foregroundStyle(Color(nsColor: .systemRed))
                Spacer(minLength: 8)
                Button("Repair") { model.repairAgents() }
            }
        }
    }

    private func readyLine(_ lastHeard: Date?, now: Date) -> String {
        let hooks = "Listening"
        guard let lastHeard else { return "\(hooks) · Nothing heard yet: it starts with a session's next step" }
        let ago = RelativeDateTimeFormatter()
        ago.unitsStyle = .abbreviated
        return "\(hooks) · Last heard from a session \(ago.localizedString(for: lastHeard, relativeTo: now))"
    }

    /// `color` nil is Claude's orange.
    private func moment(_ title: String, symbol: String,
                        _ keyPath: ReferenceWritableKeyPath<AppSettings, Bool>, _ scene: PreviewScene) -> some View {
        SettingsRow(title, symbol: symbol,
                    scene: scene, director: director) {
            Toggle(title, isOn: playing(keyPath, scene, settings: settings, director: director))
                .labelsHidden()
        }
    }
}
