import AppKit
import SwiftUI

enum DeviceSymbol {
    static func name(for model: String) -> String {
        let model = model.lowercased()
        if model.contains("ipad") || model.contains("tablet") { return "ipad" }
        if model.contains("iphone") || model.contains("android") || model.contains("phone") { return "iphone" }
        if model.contains("mac") || model.contains("windows") || model.contains("linux") { return "laptopcomputer" }
        return "iphone"
    }
}

enum DeviceText {
    /// A fixed time rather than "5 minutes ago", so the row never needs a
    /// timer to stay correct.
    @MainActor static func connectedSince(_ date: Date, now: Date = .now, calendar: Calendar = .current, language: InterfaceLanguage? = nil) -> String {
        let language = language ?? L10n.language
        if calendar.isDate(date, inSameDayAs: now) {
            return L10n.translated("Since %@", language: language, arguments: [date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: language.locale))])
        }
        return L10n.translated("Since %@", language: language, arguments: [date.formatted(.dateTime.month(.abbreviated).day().locale(language.locale))])
    }

    @MainActor static var removeMessage: String { L10n.text("It is disconnected and must pair again with a QR code, PIN or approval. Its phone settings kept on this Mac, such as custom keyboards and gestures, are deleted.") }

    @MainActor
    static func confirmRemove(_ device: TrustedDevice, host: HostController) {
        let alert = NSAlert()
        alert.messageText = L10n.text("Remove “%@”?", String(describing: device.name))
        alert.informativeText = removeMessage
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.text("Remove Device")).hasDestructiveAction = true
        alert.addButton(withTitle: L10n.text("Cancel"))
        if AppActivation.shared.present({ alert.runModal() }) == .alertFirstButtonReturn {
            host.forget(device)
        }
    }
}

struct DeviceIcon: View {
    let model: String
    var online = false

    var body: some View {
        Image(systemName: DeviceSymbol.name(for: model))
            .symbolRenderingMode(.hierarchical)
            .font(.system(size: 17))
            .foregroundStyle(.secondary)
            .frame(width: 28, height: 28)
            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if online {
                    StatusDot(color: .green)
                        .offset(x: 2, y: 2)
                }
            }
            .accessibilityHidden(true)
    }
}

/// A connected device in the menu bar panel. The disconnect button appears
/// on hover or keyboard focus to keep the list calm.
struct ConnectedDeviceRow: View {
    @Environment(HostController.self) private var host
    let device: ConnectedDevice
    @State private var hovering = false
    @FocusState private var buttonFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            ConnectedDeviceLabel(device: device)
                .accessibilityElement(children: .combine)
                .accessibilityAction(named: Text(L10n.text("Disconnect"))) { host.disconnect(device) }
            Spacer(minLength: 4)
            Button {
                host.disconnect(device)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .focused($buttonFocused)
            .opacity(hovering || buttonFocused ? 1 : 0)
            .help(L10n.text("Disconnect — the device can reconnect from the phone"))
            .accessibilityLabel(L10n.text("Disconnect %@", String(describing: device.name)))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .background(HoverBackground(active: hovering))
        .onHover { hovering = $0 }
        .contextMenu {
            Button(L10n.text("Disconnect")) { host.disconnect(device) }
            if device.remembered, let trusted = host.trusted.first(where: { $0.id == device.deviceId }) {
                Divider()
                Button(L10n.text("Remove Device…")) {
                    // Let the context menu finish closing before the modal alert starts.
                    Task { @MainActor in DeviceText.confirmRemove(trusted, host: host) }
                }
            }
        }
    }
}

struct ConnectedDeviceLabel: View {
    let device: ConnectedDevice

    var body: some View {
        HStack(spacing: 10) {
            DeviceIcon(model: device.model, online: true)
            VStack(alignment: .leading, spacing: 1) {
                Text(device.name)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    if device.secure {
                        Image(systemName: "lock.fill")
                            .imageScale(.small)
                            .help(L10n.text("Encrypted connection"))
                            .accessibilityLabel(L10n.text("Encrypted"))
                    }
                    Text(detail)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
    }

    private var detail: String {
        let since = DeviceText.connectedSince(Date(timeIntervalSince1970: TimeInterval(device.connectedAt)))
        return device.model.isEmpty ? since : "\(L10n.deviceModel(device.model)) · \(since)"
    }
}

struct DisplayApprovalRow: View {
    @Environment(HostController.self) private var host
    @Environment(Preferences.self) private var preferences
    let request: DisplayApprovalRequest
    var inMenu = false
    var waitingCount = 0

    var body: some View {
        if inMenu {
            content
                .padding(12)
                .cardBackground(tint: .accentColor)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L10n.text("Allow “%@” to view your Mac screen?", String(describing: request.deviceName)), systemImage: "display")
                .font(inMenu ? .callout.weight(.semibold) : .headline)
                .fixedSize(horizontal: false, vertical: true)
            Text(L10n.text("%@ at %@. Only approve a device you recognize.", String(describing: request.model.isEmpty ? L10n.text("Device") : L10n.deviceModel(request.model)), String(describing: request.address)))
                .font(inMenu ? .caption : .callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(request.remembered ? L10n.text("This paired device stays allowed until you revoke access in Devices.") : L10n.text("Access lasts for this connection only."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !preferences.displayEnabled {
                Text(L10n.text("Approving also turns on screen mirroring on this Mac."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if host.refusedRemoteGrant { GrantRefusedCaption() }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    if waitingCount > 0 {
                        Text(L10n.text("%@ more waiting", String(describing: waitingCount)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: true, vertical: true)
                    }
                    Spacer(minLength: 8)
                    actionButtons
                        .fixedSize(horizontal: true, vertical: true)
                }
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 8) {
                        Spacer()
                        actionButtons
                            .fixedSize(horizontal: true, vertical: true)
                    }
                    if waitingCount > 0 {
                        Text(L10n.text("%@ more waiting", String(describing: waitingCount)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .controlSize(inMenu ? .small : .regular)
        }
    }

    @ViewBuilder private var actionButtons: some View {
        Button(L10n.text("Don’t Allow")) { host.respond(to: request, allow: false) }
            .keyboardShortcut(.cancelAction)
        Button(L10n.text("Allow Screen Mirroring")) { host.respond(to: request, allow: true) }
            .buttonStyle(.borderedProminent)
    }
}

struct GrantRefusedCaption: View {
    var body: some View {
        Text(L10n.text("Use this Mac’s own trackpad, mouse or keyboard to allow access. You can let paired devices approve in Settings → Devices."))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct ApprovalRow: View {
    @Environment(HostController.self) private var host
    let request: ApprovalRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: DeviceSymbol.name(for: request.model))
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 17))
                    .foregroundStyle(.tint)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.text("“%@” wants to connect", String(describing: request.deviceName)))
                        .font(.callout.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if host.refusedRemoteGrant { GrantRefusedCaption() }
            HStack(spacing: 8) {
                Spacer()
                Button(L10n.text("Don’t Allow")) { host.respond(to: request, allow: false) }
                Button(L10n.text("Allow")) { host.respond(to: request, allow: true) }
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .padding(12)
        .cardBackground(tint: .accentColor)
    }

    private var detail: String {
        let parts = [L10n.deviceModel(request.model), request.address].filter { !$0.isEmpty }
        let source = parts.isEmpty ? "" : parts.joined(separator: " · ") + ". "
        return source + L10n.text("Only allow devices you recognize.")
    }
}
