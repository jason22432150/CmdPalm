import Speech
import SwiftUI

struct GeneralPane: View {
    @Environment(HostController.self) private var host
    @Environment(Preferences.self) private var preferences
    @Environment(Permissions.self) private var permissions
    @Environment(LoginItem.self) private var loginItem
    @Environment(Updater.self) private var updater

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section { InterfaceLanguagePicker() }
            Section {
                DescribedToggle(
                    L10n.text("Allow control from devices"),
                    detail: L10n.text("Turn off to stop input and screen mirroring from all devices without disconnecting them."),
                    isOn: Binding(get: { !host.paused }, set: { host.setPaused(!$0) })
                )
                .disabled(!host.isRunning)
                DescribedToggle(
                    L10n.text("Open at login"),
                    detail: L10n.text("Start CmdPalm in the menu bar when you log in."),
                    isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.set($0) })
                )
                if loginItem.needsApproval {
                    LabeledContent(L10n.text("CmdPalm won’t open at login until you allow it in Login Items.")) {
                        Button(L10n.text("Open Login Items")) { loginItem.openSettings() }
                    }
                    .font(.caption)
                }
                if let error = loginItem.error {
                    Text(L10n.diagnostic(error)).font(.caption).foregroundStyle(.red)
                }
            }

            Section(L10n.text("Permissions")) {
                PermissionRow(
                    title: L10n.text("Accessibility"),
                    detail: L10n.text("Lets CmdPalm move the pointer, click and type. Required."),
                    granted: permissions.canControl,
                    action: L10n.text("Open Settings…")
                ) { permissions.requestControl() }
                if !permissions.canControl {
                    Text(L10n.text("If CmdPalm is already listed and turned on, select it, remove it with the – button, then add it again. This can happen after updating to a differently signed build."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                PermissionRow(
                    title: L10n.text("Speech Recognition"),
                    detail: L10n.text("Turns speech from your phone’s microphone into text. Optional."),
                    granted: permissions.speech == .authorized,
                    action: permissions.speech == .notDetermined ? L10n.text("Allow…") : L10n.text("Open Settings…")
                ) { permissions.requestSpeech() }
            }

            Section(L10n.text("Dictation")) {
                DescribedToggle(
                    L10n.text("Allow dictation from devices"),
                    detail: L10n.text("Your phone streams microphone audio to this Mac, which transcribes it on the Mac. Speech is never sent anywhere else. Needs the encrypted connection from Phone Setup."),
                    isOn: $preferences.voiceEnabled
                )
            }

            Section {
                DescribedToggle(
                    L10n.text("Allow screen mirroring"),
                    detail: L10n.text("Show a Mac display on devices you allow. Capture stops when you leave the Display tab on your phone."),
                    isOn: $preferences.displayEnabled.grantedLocally(host)
                )
                PermissionRow(
                    title: L10n.text("Screen Recording"),
                    detail: L10n.text("Required for viewing a display. macOS may ask you to reopen CmdPalm after granting access."),
                    granted: permissions.canView,
                    action: L10n.text("Allow / Open Settings…")
                ) { permissions.requestViewing() }
                Button(L10n.text("Manage Device Access…")) { SettingsNavigation.shared.selection = .devices }
                    .help(L10n.text("Choose which paired or connected devices can view the screen"))
            } header: {
                Text(L10n.text("Display"))
            } footer: {
                Text(L10n.text("The Mac display stays awake while a device is viewing it. Locking or sleeping the Mac stops mirroring. Video is encrypted over HTTP and HTTPS. Use HTTPS to also protect the page and connection setup."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            AppFoldersSection()

            Section(L10n.text("Updates")) {
                if updater.isConfigured {
                    Toggle(L10n.text("Check for updates automatically"), isOn: Binding(get: { updater.automaticallyChecks }, set: { updater.automaticallyChecks = $0 }))
                    Toggle(L10n.text("Download and install updates automatically"), isOn: Binding(get: { updater.automaticallyDownloads }, set: { updater.automaticallyDownloads = $0 }))
                        .disabled(!updater.automaticallyChecks)
                    LabeledContent {
                        Button(L10n.text("Check Now")) { updater.checkForUpdates() }
                            .disabled(!updater.canCheck)
                    } label: {
                        Text(L10n.text("Version %@", String(describing: SystemInfo.appVersion)))
                        if let last = updater.lastChecked {
                            Text(L10n.text("Last checked %@", String(describing: last.formatted(.relative(presentation: .named).locale(L10n.locale)))))
                        }
                    }
                } else {
                    LabeledContent(L10n.text("Version %@", String(describing: SystemInfo.appVersion))) {
                        Text(L10n.text("Updates are off in development builds."))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .settingsForm()
        .onAppear {
            loginItem.refresh()
            permissions.refresh()
        }
    }
}
