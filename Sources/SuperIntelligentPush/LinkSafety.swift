import Foundation
import SwiftUI

// Which links in messages can be tapped: https only, to sites the user added in Settings.
// This limits where a tap can go. It does not scan pages for malware.
enum ApprovedSites {
    static let key = "approvedSites"  // One site per line.

    // "https://www.Example.com/page" and "example.com" both become "example.com".
    // nil for anything that isn't a plain site name: IP addresses, look-alike letters, user names, spaces.
    static func normalize(_ text: String) -> String? {
        var name = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if name.contains("://") {
            guard let url = URL(string: name), url.user == nil, let host = url.host else { return nil }
            name = host
        } else if name.hasSuffix("/") {
            name.removeLast()
        }
        if name.hasPrefix("www.") { name.removeFirst(4) }
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-.")
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2,
              name.allSatisfy({ allowed.contains($0) }),
              labels.allSatisfy({ !$0.isEmpty && !$0.hasPrefix("xn--") }),
              labels.last?.contains(where: { $0.isLetter }) == true else { return nil }
        return name
    }

    static func list(_ stored: String) -> [String] {
        stored.split(separator: "\n").map(String.init)
    }

    static func allows(_ url: URL, stored: String) -> Bool {
        guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443,
              let host = url.host, let site = normalize(host) else { return false }
        return list(stored).contains(site)
    }
}

// The message text with approved links made tappable. Only addresses written out as https://… count.
func linkedText(_ body: String, stored: String) -> (text: AttributedString, blocked: Bool) {
    var text = AttributedString(body)
    var blocked = false
    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    for match in detector?.matches(in: body, range: NSRange(body.startIndex..., in: body)) ?? [] {
        guard let url = match.url, let range = Range(match.range, in: body) else { continue }
        if body[range].lowercased().hasPrefix("https://"), ApprovedSites.allows(url, stored: stored),
           let target = Range(range, in: text) {
            text[target].link = url
            text[target].underlineStyle = .single
        } else {
            blocked = true
        }
    }
    return (text, blocked)
}

// A message body. Tapping a link shows the full address before anything opens.
struct MessageBody: View {
    let content: String

    @AppStorage(ApprovedSites.key) private var sites = ""
    @State private var pending: URL?

    var body: some View {
        let linked = linkedText(content, stored: sites)
        VStack(alignment: .leading, spacing: 4) {
            Text(linked.text)
                .font(.body)
                .textSelection(.enabled)
                .environment(\.openURL, OpenURLAction { url in
                    if ApprovedSites.allows(url, stored: sites) { pending = url }
                    return .handled
                })
            if linked.blocked {
                Label("Link off: only https links to approved sites can be tapped.", systemImage: "link")
                    .font(.caption)
                    .detailText()
            }
        }
        .alert("Open this link?", isPresented: Binding(
            get: { pending != nil },
            set: { if !$0 { pending = nil } }
        ), presenting: pending) { url in
            Button("Open") { UIApplication.shared.open(url) }
            Button("Cancel", role: .cancel) {}
        } message: { url in
            Text(url.absoluteString)
        }
    }
}

// Settings screen: add and remove approved sites.
struct ApprovedSitesView: View {
    @AppStorage(ApprovedSites.key) private var sites = ""
    @State private var entry = ""
    @State private var error = ""

    var body: some View {
        List {
            Section {
                TextField("Site name, such as example.com", text: $entry)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit(add)
                Button("Add site", action: add)
            } footer: {
                Text(error.isEmpty ? "Only https links to these exact sites can be tapped. Subdomains are added separately." : error)
            }
            Section("Approved") {
                if sites.isEmpty {
                    Text("No sites yet. Links in messages are off.").detailText()
                }
                ForEach(ApprovedSites.list(sites), id: \.self) { Text($0) }
                    .onDelete { offsets in
                        var list = ApprovedSites.list(sites)
                        list.remove(atOffsets: offsets)
                        sites = list.joined(separator: "\n")
                    }
            }
            Section {
                Text("Approve only sites you trust. SI Push does not check pages for malware.")
            }
        }
        .navigationTitle("Approved sites")
    }

    private func add() {
        guard let site = ApprovedSites.normalize(entry) else {
            error = "Enter a site name such as example.com. IP addresses and special characters aren't accepted."
            return
        }
        var list = ApprovedSites.list(sites)
        if !list.contains(site) { list.append(site) }
        sites = list.sorted().joined(separator: "\n")
        entry = ""
        error = ""
    }
}
