import SwiftUI
import UIKit

// How a user or developer asks for a feature or reports a bug: a new issue on the project's GitHub
// page, with the right form already chosen. The app holds no GitHub password or token; GitHub itself
// asks the person to sign in. GitHub Actions in the repository then labels and checks the request.
enum Feedback {
    static let repository = "https://github.com/rastawarlord/si-notify"

    enum Kind {
        case bug, feature

        var template: String { self == .bug ? "bug_report.yml" : "feature_request.yml" }
        var title: String { self == .bug ? String(localized: "Report a bug") : String(localized: "Request a feature") }
        var symbol: String { self == .bug ? "ladybug" : "lightbulb" }
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    // The form's fields can be filled in from the address. Only the app and system versions are added:
    // never the server address, the pairing code or any message.
    static func url(_ kind: Kind, appVersion: String = appVersion, system: String) -> URL {
        var parts = URLComponents(string: repository + "/issues/new")!
        var items = [URLQueryItem(name: "template", value: kind.template)]
        if kind == .bug {
            items.append(URLQueryItem(name: "app-version", value: appVersion))
            items.append(URLQueryItem(name: "system", value: system))
        }
        parts.queryItems = items
        return parts.url!
    }
}

// The two buttons, for Settings.
struct FeedbackSection: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            ForEach([Feedback.Kind.bug, .feature], id: \.title) { kind in
                Button {
                    openURL(Feedback.url(kind, system: "iOS \(UIDevice.current.systemVersion)"))
                } label: {
                    Label(kind.title, systemImage: kind.symbol)
                }
            }
        } header: {
            Text("Feedback")
        } footer: {
            Text("Opens GitHub in your browser. Anyone with a free GitHub account can send feedback, and it is public. Only the app and iOS versions are filled in for you.")
        }
    }
}
