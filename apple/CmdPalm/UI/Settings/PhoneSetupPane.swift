import SwiftUI
import UniformTypeIdentifiers

struct PhoneSetupPane: View {
    @Environment(HostController.self) private var host
    @Environment(Preferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Step(1, L10n.text("Join the same Wi-Fi network as this Mac."))
                    Step(2, L10n.text("Scan the QR code with the phone’s camera, or type the address in its browser and enter the PIN."))
                    Step(3, L10n.text("Add CmdPalm to the Home Screen to use it full screen: Share → Add to Home Screen on iPhone and iPad, or the browser menu on Android."))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                PairingCard(qrSize: 180)
                    .frame(maxWidth: 320)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } header: {
                Text(L10n.text("Connect a Device"))
            }

            Section(L10n.text("Pairing")) {
                DescribedToggle(
                    L10n.text("Allow pairing with a PIN"),
                    detail: L10n.text("Devices can pair by typing the six-digit PIN shown with the QR code. The PIN only works while it’s on screen here, and for a few minutes after. Scanning the QR code always works."),
                    isOn: $preferences.allowPin.grantedLocally(host)
                )
                DescribedToggle(
                    L10n.text("Allow devices to ask to pair"),
                    detail: L10n.text("A device can ask for access without a code, and you approve it on this Mac."),
                    isOn: $preferences.allowApproval.grantedLocally(host)
                )
            }

            Section(L10n.text("Network")) {
                Picker(selection: $preferences.linkAddress) {
                    ForEach(Preferences.LinkAddress.allCases) { option in
                        Text(option.label(
                            hostName: SystemInfo.bonjourHostName,
                            addresses: host.pairing?.addresses ?? [],
                            custom: preferences.customLinkAddress
                        ))
                        .tag(option)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.text("Address in the QR code"))
                        Text(L10n.text("Mac Name keeps working when the IP address changes. Some Android phones can’t open .local names; choose IP Address for them. Custom is for a VPN or a proxy you set up yourself."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if preferences.linkAddress == .custom {
                    CustomAddressField()
                }
                PortField()
            }

            EncryptedConnectionSection()
        }
        .settingsForm()
        .onAppear { if host.isRunning { host.refreshPairing() } }
    }
}

private struct Step: View {
    let number: Int
    let text: String

    init(_ number: Int, _ text: String) {
        self.number = number
        self.text = text
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(.tint, in: Circle())
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PortField: View {
    @Environment(HostController.self) private var host
    @Environment(Preferences.self) private var preferences
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent {
            HStack(spacing: 8) {
                TextField(L10n.text("Port"), text: $text, prompt: Text(String(Preferences.defaultPort)))
                    .labelsHidden()
                    .frame(width: 70)
                    .multilineTextAlignment(.trailing)
                    .focused($focused)
                    .onSubmit(apply)
                if parsed != preferences.port {
                    Button(L10n.text("Apply"), action: apply).disabled(parsed == nil)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text("Port"))
                Group {
                    if host.preferredPortTaken, let port = host.port {
                        Text(L10n.text("Port %@ is in use by another app, so CmdPalm is using %@.", String(describing: String(preferences.port)), String(describing: String(port))))
                    } else if parsed == nil, !text.isEmpty {
                        Text(L10n.text("Use a number from 1024 to 65535.")).foregroundStyle(.red)
                    } else {
                        Text(L10n.text("Devices connect on this port. Changing it changes the pairing link."))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .onAppear { text = String(preferences.port) }
    }

    private var parsed: Int? {
        Int(text.trimmingCharacters(in: .whitespaces)).flatMap(Preferences.validPort)
    }

    private func apply() {
        guard let port = parsed else { return }
        preferences.port = port
        focused = false
    }
}

private struct CustomAddressField: View {
    @Environment(HostController.self) private var host
    @Environment(Preferences.self) private var preferences
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent {
            HStack(spacing: 8) {
                TextField(L10n.text("Custom address"), text: $text, prompt: Text(verbatim: "mac.example.com"))
                    .labelsHidden()
                    .frame(minWidth: 180)
                    .autocorrectionDisabled()
                    .focused($focused)
                    .onSubmit(apply)
                if let addresses = host.pairing?.addresses, !addresses.isEmpty {
                    Menu {
                        ForEach(addresses, id: \.self) { address in
                            Button(menuTitle(address)) {
                                text = address
                                apply()
                            }
                        }
                    } label: {
                        Image(systemName: "network")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help(L10n.text("Use one of this Mac’s addresses"))
                    .accessibilityLabel(L10n.text("Use one of this Mac’s addresses"))
                }
                if trimmed != preferences.customLinkAddress {
                    Button(L10n.text("Apply"), action: apply)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text("Custom address"))
                Text(L10n.text("Another of this Mac’s addresses, such as a VPN’s, a name for this Mac from your own DNS, or the https address of a proxy you set up. Without a port, CmdPalm’s port is added. CmdPalm also accepts connections that use this name."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { text = preferences.customLinkAddress }
    }

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func menuTitle(_ address: String) -> String {
        host.pairing?.vpnAddresses.contains(address) == true ? "\(address) (VPN)" : address
    }

    private func apply() {
        preferences.customLinkAddress = trimmed
        focused = false
    }
}

/// Steps for trusting CmdPalm's certificate, which phones need before they
/// allow the microphone and other features on a local address.
private struct EncryptedConnectionSection: View {
    @Environment(HostController.self) private var host
    @State private var platform = Platform.apple

    enum Platform: String, CaseIterable, Identifiable {
        case apple, android
        var id: Self { self }
    }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.text("Dictation and some phone features only work over an encrypted (HTTPS) connection. Install CmdPalm’s certificate on your phone once to turn it on. The certificate was created on this Mac and only covers local network addresses, never websites."))
                    .fixedSize(horizontal: false, vertical: true)
                Label(L10n.text("On Android, installing CmdPalm as an app, rather than a Home Screen shortcut, needs the encrypted connection, because Chrome only installs web apps over HTTPS."),
                      systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Picker(L10n.text("Phone"), selection: $platform) {
                Text(L10n.text("iPhone and iPad")).tag(Platform.apple)
                Text("Android").tag(Platform.android)
            }
            .pickerStyle(.segmented)

            if let pairing = host.pairing, host.isRunning {
                let certificateLink = "\(pairing.address)/cmdpalm.crt"
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 6) {
                        QRCodeView(text: certificateLink, size: 110, label: L10n.text("Certificate QR code"))
                        Text(L10n.text("Certificate")).font(.caption).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(steps(certificateLink).enumerated()), id: \.offset) { index, step in
                            Step(index + 1, step)
                        }
                    }
                }
                .padding(.vertical, 4)

                LabeledContent {
                    VStack(spacing: 6) {
                        QRCodeView(text: secureLink(pairing), size: 110)
                        Text(L10n.text("Encrypted link")).font(.caption).foregroundStyle(.secondary)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.text("Then scan this code to pair over the encrypted connection."))
                        AddressRow(address: pairing.secureAddress)
                        if !pairing.caFingerprint.isEmpty {
                            Text(L10n.text("SHA-256 fingerprint: %@", String(describing: pairing.caFingerprint)))
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            LabeledContent {
                Button(L10n.text("Save Certificate…"), action: saveCertificate)
                    .disabled(!host.isRunning)
            } label: {
                Text(L10n.text("Certificate file"))
                Text(L10n.text("For a device that can’t scan the code."))
            }
        } header: {
            Text(L10n.text("Encrypted Connection"))
        }
    }

    private func steps(_ link: String) -> [String] {
        switch platform {
        case .apple:
            [
                L10n.text("Scan the certificate code, or open %@ in Safari, and tap Allow.", String(describing: link)),
                L10n.text("Open Settings → General → VPN & Device Management, choose the CmdPalm profile and tap Install."),
                L10n.text("Open Settings → General → About → Certificate Trust Settings and turn on CmdPalm."),
            ]
        case .android:
            [
                L10n.text("Scan the certificate code, or open %@ in Chrome, to download it.", String(describing: link)),
                L10n.text("Open Settings → Security → More security settings → Encryption & credentials → Install a certificate → CA certificate."),
                L10n.text("Choose the downloaded cmdpalm.crt file."),
            ]
        }
    }

    private func secureLink(_ pairing: PairingInfo) -> String {
        guard let fragment = pairing.link.range(of: "/#") else { return pairing.secureAddress }
        return pairing.secureAddress + pairing.link[fragment.lowerBound...]
    }

    private func saveCertificate() {
        let data = host.certificate()
        guard !data.isEmpty else {
            AppActivation.shared.present {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = L10n.text("Certificate Unavailable")
                alert.informativeText = L10n.text("CmdPalm’s certificate could not be loaded right now. Wait for CmdPalm to finish starting or check Encrypted Connection settings, then try again.")
                alert.addButton(withTitle: L10n.text("OK"))
                alert.runModal()
            }
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "CmdPalm.crt"
        panel.allowedContentTypes = [UTType(filenameExtension: "crt") ?? .x509Certificate]
        AppActivation.shared.present {
            guard panel.runModal() == .OK, let url = panel.url else { return }
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = L10n.text("Couldn’t save certificate")
                alert.informativeText = L10n.diagnostic(error.localizedDescription)
                alert.addButton(withTitle: L10n.text("OK"))
                alert.runModal()
            }
        }
    }
}
