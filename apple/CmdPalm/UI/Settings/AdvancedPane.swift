import SwiftUI

struct AdvancedPane: View {
    @Environment(HostController.self) private var host
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section(L10n.text("Server")) {
                LabeledContent(L10n.text("Status")) {
                    HStack(spacing: 6) {
                        StatusDot(color: statusColor)
                        Text(statusText)
                            .multilineTextAlignment(.trailing)
                            .textSelection(.enabled)
                    }
                }
                if let pairing = host.pairing, host.isRunning, !pairing.addresses.isEmpty {
                    LabeledContent(pairing.addresses.count == 1 ? L10n.text("IP address") : L10n.text("IP addresses")) {
                        Text(pairing.addresses.map { pairing.vpnAddresses.contains($0) ? "\($0) (VPN)" : $0 }.joined(separator: "\n"))
                            .font(.body.monospaced())
                            .multilineTextAlignment(.trailing)
                            .textSelection(.enabled)
                            .foregroundStyle(.secondary)
                    }
                }
                DescribedToggle(
                    L10n.text("Accept connections through a proxy on this Mac"),
                    detail: L10n.text("Only for a reverse proxy you run on this Mac, such as Caddy, nginx or a VPN’s HTTPS sharing. CmdPalm then believes the proxy about which device is connecting and whether the connection is encrypted. Leave this off otherwise."),
                    isOn: $preferences.allowLocalProxy.grantedLocally(host)
                )
                LabeledContent {
                    Button(L10n.text("Restart Server")) { host.restart() }
                } label: {
                    Text(L10n.text("Restart the server"))
                    Text(L10n.text("Every device disconnects briefly and reconnects on its own."))
                }
            }

            Section(L10n.text("Troubleshooting")) {
                Picker(selection: $preferences.logLevel) {
                    ForEach(Preferences.LogLevel.allCases) { level in
                        Text(level.title).tag(level)
                    }
                } label: {
                    Text(L10n.text("Log detail"))
                    Text(L10n.text("Takes effect the next time CmdPalm opens."))
                }
                LabeledContent {
                    HStack {
                        Button(L10n.text("Show Log")) {
                            NSWorkspace.shared.activateFileViewerSelecting([SystemInfo.logFile])
                        }
                        Button(L10n.text("Show Data Folder")) {
                            NSWorkspace.shared.open(SystemInfo.dataDirectory)
                        }
                    }
                } label: {
                    Text(L10n.text("Files"))
                    Text(L10n.text("Logs never contain what you type."))
                }
                LabeledContent {
                    Button(L10n.text("Show Guide")) { WelcomeWindowController.show() }
                } label: {
                    Text(L10n.text("Welcome guide"))
                    Text(L10n.text("Walks through permissions and pairing again."))
                }
            }
        }
        .settingsForm()
    }

    private var statusText: String {
        switch host.status {
        case .starting: L10n.text("Starting…")
        case .stopped: L10n.text("Stopped")
        case let .failed(message): L10n.text("Couldn’t start: %@", L10n.diagnostic(message))
        case let .running(port): host.paused ? L10n.text("Paused on port %@", String(describing: String(port))) : L10n.text("Running on port %@", String(describing: String(port)))
        }
    }

    private var statusColor: Color {
        switch host.status {
        case .running: host.paused ? .orange : .green
        case .starting: .yellow
        case .stopped: .gray
        case .failed: .red
        }
    }
}
