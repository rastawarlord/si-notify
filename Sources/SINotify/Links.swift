import SwiftUI

// Every link in a message can be tapped, whatever its protocol or sender.
// Finds web and email addresses, plus anything written as protocol://… or tel:, sms:, mailto: and the like.
func linkedText(_ body: String) -> AttributedString {
    var text = AttributedString(body)

    func link(_ url: URL, _ range: Range<String.Index>) {
        if let target = Range(range, in: text) {
            text[target].link = url
            text[target].underlineStyle = .single
        }
    }

    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    for match in detector?.matches(in: body, range: NSRange(body.startIndex..., in: body)) ?? [] {
        if let url = match.url, let range = Range(match.range, in: body) { link(url, range) }
    }

    // Protocols the detector doesn't know. These run second so the full written address wins.
    let pattern = #"(?i)\b(?:[a-z][a-z0-9+.-]*://|(?:mailto|tel|sms|facetime|magnet|geo):)[^\s<>"]+"#
    let regex = try? NSRegularExpression(pattern: pattern)
    for match in regex?.matches(in: body, range: NSRange(body.startIndex..., in: body)) ?? [] {
        guard var range = Range(match.range, in: body) else { continue }
        // Leave sentence punctuation out of the link.
        while let last = body[range].last, ".,;:!?)]}'".contains(last) {
            range = range.lowerBound..<body.index(before: range.upperBound)
        }
        if let url = URL(string: String(body[range])) { link(url, range) }
    }
    return text
}

// A message body. Tapping a link opens it straight away.
struct MessageBody: View {
    let content: String

    var body: some View {
        Text(linkedText(content))
            .font(.body)
            .textSelection(.enabled)
    }
}
