import SwiftUI

struct DevicesPane: View {
    @Environment(HostController.self) private var host
    @Environment(Preferences.self) private var preferences
    @Environment(Permissions.self) private var permissions
    @State private var confirmForgetAll = false

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            if let issue = host.deviceDataIssue {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(issue.title, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(issue.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(L10n.text("Try Again")) { host.retryDeviceData() }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                }
            }
            Section(L10n.text("Approvals")) {
                DescribedToggle(
                    L10n.text("Let paired devices approve requests"),
                    detail: L10n.text("Paired devices can then use their trackpad and keyboard to approve pairing and screen-mirroring requests, and to turn on screen mirroring, shell commands, PIN pairing, pairing requests or connections through a proxy. Leave this off unless every paired device is yours. Turning it on needs this Mac’s own trackpad, mouse or keyboard."),
                    isOn: $preferences.allowDeviceApprovals.grantedLocally(host)
                )
            }

            Section(L10n.text("Screen Mirroring")) {
                VStack(alignment: .leading, spacing: 8) {
                    if !preferences.displayEnabled {
                        Label(L10n.text("Screen mirroring is off on this Mac"), systemImage: "display")
                    } else if !permissions.canView {
                        Label(L10n.text("Screen Recording permission is needed"), systemImage: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                    } else {
                        Label(L10n.text("Ready to share a display"), systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    Text(L10n.text("Turn on Allow screen mirroring for each device below. Devices without this access can still use the trackpad and keyboard."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        if preferences.displayEnabled && !permissions.canView {
                            Button(L10n.text("Allow Screen Recording…")) { permissions.requestViewing() }
                                .fixedSize()
                        }
                        Button(L10n.text("Display Settings…")) { SettingsNavigation.shared.selection = .general }
                            .fixedSize()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
            Section(L10n.text("Connected Now")) {
                if host.connected.isEmpty {
                    Text(L10n.text("No devices are connected right now."))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(host.connected, id: \.session) { device in
                        ConnectedSettingsRow(device: device)
                    }
                }
            }

            Section {
                if host.trusted.isEmpty, host.hasDeviceData, host.deviceDataIssue == nil {
                    Text(L10n.text("No devices are paired, but this Mac still keeps data from earlier ones, such as their phone settings. Pair a device again to restore its settings, or remove everything."))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if host.trusted.isEmpty {
                    Text(L10n.text("Devices you pair appear here. They reconnect without a code until you remove them."))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(host.trusted, id: \.id) { device in
                        TrustedDeviceRow(device: device, session: host.connected.first { $0.remembered && $0.deviceId == device.id })
                    }
                }
            } header: {
                Text(L10n.text("Paired Devices"))
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.text("Each device’s phone settings, such as custom keyboards and gestures, are kept on this Mac and deleted when you remove the device."))
                        .fixedSize(horizontal: false, vertical: true)
                    if host.hasDeviceData {
                        HStack {
                            Spacer()
                            Button(L10n.text("Remove All…"), role: .destructive) { confirmForgetAll = true }
                        }
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .settingsForm()
        .confirmationDialog(host.trusted.isEmpty ? L10n.text("Remove all device data?") : L10n.text("Remove all paired devices?"), isPresented: $confirmForgetAll) {
            Button(L10n.text("Remove All"), role: .destructive) { host.forgetAllDevices() }
        } message: {
            Text(host.trusted.isEmpty
                ? L10n.text("Phone settings and pairing records kept on this Mac are deleted, and any connected devices are disconnected. Earlier devices must pair again and start with no saved settings here.")
                : L10n.text("They are disconnected and must pair again with a QR code, PIN or approval. All phone settings kept on this Mac are deleted."))
        }
    }
}

private struct ConnectedSettingsRow: View {
    @Environment(HostController.self) private var host
    let device: ConnectedDevice

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                ConnectedDeviceLabel(device: device)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                    .accessibilityElement(children: .combine)
                Button(L10n.text("Disconnect")) { host.disconnect(device) }
                    .fixedSize()
                    .help(L10n.text("Disconnect this device; it can reconnect from the phone"))
            }
            DeviceScreenAccessRow(name: device.name, temporary: !device.remembered, allowed: Binding(
                get: { device.displayAllowed },
                set: {
                    if device.remembered { host.setDisplayAllowed(device.deviceId, allowed: $0) }
                    else { host.setTemporaryDisplayAllowed(device.session, allowed: $0) }
                }
            ))
            .padding(.leading, 38)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TrustedDeviceRow: View {
    @Environment(HostController.self) private var host
    let device: TrustedDevice
    let session: ConnectedDevice?
    @State private var name = ""
    @State private var renaming = false
    @State private var confirmForget = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                DeviceIcon(model: device.model, online: session != nil)
                    .help(session != nil ? L10n.text("Connected") : L10n.text("Not connected"))
                VStack(alignment: .leading, spacing: 3) {
                    nameField
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
                Button(L10n.text("Remove…")) { confirmForget = true }
                    .fixedSize()
            }
            DeviceScreenAccessRow(name: device.name, allowed: Binding(get: { device.displayAllowed }, set: { host.setDisplayAllowed(device.id, allowed: $0) }))
                .padding(.leading, 38)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contextMenu {
            Button(L10n.text("Rename")) { startRenaming() }
            if let session {
                Button(L10n.text("Disconnect")) { host.disconnect(session) }
            }
            Divider()
            Button(L10n.text("Remove…"), role: .destructive) { confirmForget = true }
        }
        .onAppear { name = device.name }
        .onChange(of: device.name) { _, new in if !renaming { name = new } }
        .confirmationDialog(L10n.text("Remove “%@”?", String(describing: device.name)), isPresented: $confirmForget) {
            Button(L10n.text("Remove Device"), role: .destructive) { host.forget(device) }
        } message: {
            Text(DeviceText.removeMessage)
        }
    }

    @ViewBuilder
    private var nameField: some View {
        if renaming {
            TextField(L10n.text("Name"), text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 240)
                .focused($nameFocused)
                .onSubmit(commit)
                .onExitCommand {
                    name = device.name
                    renaming = false
                }
                .onChange(of: nameFocused) { _, focused in
                    if !focused { commit() }
                }
                .onAppear { nameFocused = true }
        } else {
            HStack(spacing: 4) {
                Text(device.name)
                    .lineLimit(1)
                    .help(device.name)
                Button(action: startRenaming) {
                    Image(systemName: "pencil")
                        .imageScale(.small)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help(L10n.text("Rename"))
                .accessibilityLabel(L10n.text("Rename %@", String(describing: device.name)))
            }
        }
    }

    private func startRenaming() {
        name = device.name
        renaming = true
    }

    private func commit() {
        guard renaming else { return }
        renaming = false
        host.rename(device, to: name)
    }

    private var detail: String {
        var parts: [String] = []
        if !device.model.isEmpty { parts.append(L10n.deviceModel(device.model)) }
        if session != nil {
            parts.append(L10n.text("Connected"))
        } else if device.lastSeen > 0 {
            let date = Date(timeIntervalSince1970: TimeInterval(device.lastSeen))
            parts.append(L10n.text("Last used %@", String(describing: date.formatted(.relative(presentation: .named).locale(L10n.locale)))))
        }
        let paired = Date(timeIntervalSince1970: TimeInterval(device.pairedAt))
        parts.append(L10n.text("Paired %@", String(describing: paired.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: L10n.locale)))))
        return parts.joined(separator: " · ")
    }
}

/// A separate line keeps the form's toggle label sizing from squeezing the
/// device name or destructive action, even at the minimum window width.
private struct DeviceScreenAccessRow: View {
    let name: String
    var temporary = false
    @Binding var allowed: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text("Allow screen mirroring"))
                Text(temporary ? L10n.text("For this connection only") : (allowed ? L10n.text("Allowed when screen mirroring is on") : L10n.text("Screen mirroring is off for this device")))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(L10n.text("Allow screen mirroring for %@", String(describing: name)), isOn: $allowed)
                .labelsHidden()
                .toggleStyle(.switch)
                .fixedSize()
                .accessibilityLabel(L10n.text("Allow screen mirroring for %@", String(describing: name)))
        }
    }
}
