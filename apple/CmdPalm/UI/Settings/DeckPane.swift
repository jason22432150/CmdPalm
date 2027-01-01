import SwiftUI
import UniformTypeIdentifiers

struct DeckPane: View {
    @Environment(HostController.self) private var host
    @Environment(Preferences.self) private var preferences
    @State private var error: LocalizedNativeMessage?
    @State private var confirmReset = false
    @State private var confirmShell = false

    var body: some View {
        Form {
            Section {
                Text(L10n.text("The deck is a grid of buttons on your phone that open apps, press shortcuts, type text and more. To change it, tap Edit on the phone’s Deck tab. Every paired device shares the same deck."))
                    .fixedSize(horizontal: false, vertical: true)
                LabeledContent(L10n.text("Current deck"), value: summary)
            }

            Section(L10n.text("Backup")) {
                LabeledContent {
                    HStack {
                        Button(L10n.text("Import…"), action: importDeck)
                        Button(L10n.text("Export…"), action: exportDeck)
                    }
                } label: {
                    Text(L10n.text("Deck file"))
                    Text(L10n.text("Export a copy, or import one. Importing replaces the deck on every device."))
                }
                LabeledContent {
                    Button(L10n.text("Reset…"), role: .destructive) { confirmReset = true }
                } label: {
                    Text(L10n.text("Start over with the default deck"))
                    Text(L10n.text("Replaces every page and button."))
                }
                if let error {
                    Label(error.text, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section(L10n.text("Shell Commands")) {
                DescribedToggle(
                    L10n.text("Allow buttons to run shell commands"),
                    detail: L10n.text("Buttons can run any command as your user account, and open links to files, terminals and file servers. Only turn this on if you trust every paired device."),
                    isOn: Binding(
                        get: { preferences.allowShell },
                        set: { newValue in
                            if !newValue { preferences.allowShell = false } else if host.allowsGrant() { confirmShell = true }
                        }
                    )
                )
            }
        }
        .settingsForm()
        .confirmationDialog(L10n.text("Reset the deck?"), isPresented: $confirmReset) {
            Button(L10n.text("Reset Deck"), role: .destructive) {
                error = nil
                Task {
                    do {
                        try await host.resetDeck()
                    } catch let failure as HostError {
                        if case let .Failed(message) = failure { self.error = LocalizedNativeMessage("Couldn’t reset the deck: %@", diagnostic: message) }
                    } catch {
                        self.error = LocalizedNativeMessage("Couldn’t reset the deck: %@", diagnostic: error.localizedDescription)
                    }
                }
            }
        } message: {
            Text(L10n.text("Every page and button is replaced with the defaults on all devices. Export first to keep a copy."))
        }
        .confirmationDialog(L10n.text("Allow shell commands?"), isPresented: $confirmShell) {
            Button(L10n.text("Allow Shell Commands"), role: .destructive) { if host.allowsGrant() { preferences.allowShell = true } }
        } message: {
            Text(L10n.text("Deck buttons will be able to run commands with full access to your files. Paired devices can create such buttons."))
        }
    }

    private var summary: String {
        let deck = host.deckSummary
        let pages = Int(deck.pages)
        let tiles = Int(deck.buttons)
        let pageText = pages == 1 ? L10n.text("1 page") : L10n.text("%@ pages", String(describing: pages))
        let tileText = tiles == 1 ? L10n.text("1 button") : L10n.text("%@ buttons", String(describing: tiles))
        return L10n.text("%@, %@", String(describing: pageText), String(describing: tileText))
    }

    private func exportDeck() {
        error = nil
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "CmdPalm Deck.json"
        panel.allowedContentTypes = [.json]
        let json = host.deckJSON()
        AppActivation.shared.present {
            guard panel.runModal() == .OK, let url = panel.url else { return }
            do {
                try Data(json.utf8).write(to: url, options: .atomic)
            } catch {
                self.error = LocalizedNativeMessage("Couldn’t save the deck: %@", diagnostic: error.localizedDescription)
            }
        }
    }

    private func importDeck() {
        error = nil
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        AppActivation.shared.present {
            guard panel.runModal() == .OK, let url = panel.url else { return }
            do {
                // Checked before reading, so picking a huge file can't stall the app.
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                let limit = Int(maxDeckFileBytes())
                let tooLarge = LocalizedNativeMessage("That file is too large for a CmdPalm deck. Deck files must be smaller than %@.", argument: ByteCountFormatter.string(fromByteCount: Int64(limit), countStyle: .memory))
                guard size < limit else {
                    self.error = tooLarge
                    return
                }
                let data = try Data(contentsOf: url)
                guard data.count < limit else {
                    self.error = tooLarge
                    return
                }
                guard !data.isEmpty, let json = String(data: data, encoding: .utf8) else {
                    self.error = LocalizedNativeMessage("That file isn’t a CmdPalm deck.")
                    return
                }
                Task {
                    do {
                        try await host.importDeck(json)
                    } catch let failure as HostError {
                        if case let .Failed(message) = failure { self.error = LocalizedNativeMessage("Couldn’t import the deck: %@", diagnostic: message) }
                    } catch {
                        self.error = LocalizedNativeMessage("Couldn’t import the deck: %@", diagnostic: error.localizedDescription)
                    }
                }
            } catch {
                self.error = LocalizedNativeMessage("Couldn’t read the file: %@", diagnostic: error.localizedDescription)
            }
        }
    }
}
