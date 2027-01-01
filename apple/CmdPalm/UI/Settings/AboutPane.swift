import AppKit
import SwiftUI

struct AboutPane: View {
    static let website = URL(string: "https://cmdpalm.app")!
    static let repository = URL(string: "https://github.com/rahatsagor/CmdPalm")!

    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 112, height: 112)
                    .accessibilityHidden(true)
                Text("CmdPalm")
                    .font(.largeTitle.weight(.bold))
                    .padding(.top, 8)
                Text(versionText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .padding(.top, 2)
                    .contextMenu {
                        Button(L10n.text("Copy Version")) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString("CmdPalm \(versionText)", forType: .string)
                        }
                    }
                Text(L10n.text("Your phone as a trackpad, keyboard, button deck and screen mirror for your Mac."))
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)

                links
                    .padding(.top, 24)

                privacy
                    .frame(maxWidth: 440)
                    .padding(.top, 32)

                Text(L10n.text("© 2026 CmdPalm. Free and open source under the GNU AGPL v3."))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 24)
                if let licenses = Bundle.main.url(forResource: "ThirdPartyNotices", withExtension: "txt") {
                    Button(L10n.text("Licenses and third-party notices")) { openURL(licenses) }
                        .buttonStyle(.link)
                        .font(.caption)
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .softScrollEdge()
    }

    private var versionText: String {
        L10n.text("Version %@ (%@) · Core %@", String(describing: SystemInfo.appVersion), String(describing: SystemInfo.buildNumber), String(describing: coreVersion()))
    }

    private var links: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                linkButton(L10n.text("Website"), symbol: "globe", url: Self.website)
                linkButton(L10n.text("Release Notes"), symbol: "sparkles", url: Self.repository.appending(path: "releases"))
                linkButton(L10n.text("Source Code"), symbol: "chevron.left.forwardslash.chevron.right", url: Self.repository)
                linkButton(L10n.text("Report a Problem"), symbol: "exclamationmark.bubble", url: Self.repository.appending(path: "issues/new/choose"))
            }
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    linkButton(L10n.text("Website"), symbol: "globe", url: Self.website)
                    linkButton(L10n.text("Release Notes"), symbol: "sparkles", url: Self.repository.appending(path: "releases"))
                }
                HStack(spacing: 8) {
                    linkButton(L10n.text("Source Code"), symbol: "chevron.left.forwardslash.chevron.right", url: Self.repository)
                    linkButton(L10n.text("Report a Problem"), symbol: "exclamationmark.bubble", url: Self.repository.appending(path: "issues/new/choose"))
                }
            }
        }
        .controlSize(.large)
    }

    private func linkButton(_ title: String, symbol: String, url: URL) -> some View {
        Button {
            openURL(url)
        } label: {
            Label(title, systemImage: symbol)
                .fixedSize()
        }
        .glassButtonStyle()
        .help(url.absoluteString)
    }

    private var privacy: some View {
        HStack(alignment: .top, spacing: 12) {
            SymbolBadge(symbol: "lock.fill", color: .blue, size: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text("Private by design"))
                    .font(.headline)
                Text(L10n.text("CmdPalm works entirely on your local network. There are no accounts, analytics or cloud services. Only update checks go online, to GitHub."))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .cardBackground(cornerRadius: 12)
    }
}
