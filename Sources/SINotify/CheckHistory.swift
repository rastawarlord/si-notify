import SwiftUI

// When the app asked the server, and whether it got through. Kept on this device for 30 days.
//
// Stored as one number per line: seconds since 1970, below zero for a check that failed. A new check
// adds one line to the end of the file. The app checks every 20 seconds while open, so rewriting the
// whole file each time (up to some 370 KB) would waste power and flash storage. The file is rewritten
// only now and then, when enough outdated lines have piled up.
final class CheckLog {
    struct Check: Identifiable, Equatable {
        let at: Date
        let ok: Bool
        var id: Date { at }
    }

    static let keepDays = 30
    static let most = 20_000
    static let spare = 500  // Outdated lines the file may carry before it is rewritten.
    static let standard = CheckLog(file: URL.applicationSupportDirectory.appendingPathComponent("checks.log"))

    private let file: URL?  // nil: only in memory.
    private var stamps: [Double] = []
    private(set) var linesInFile = 0
    private(set) var rewrites = 0  // How often the whole file was written; for tests.

    init(file: URL?) {
        self.file = file
        guard let file else { return }
        if let text = try? String(contentsOf: file, encoding: .utf8) {
            let lines = text.split(separator: "\n")
            linesInFile = lines.count
            stamps = lines.compactMap { Double($0) }
        } else {
            // The history used to be one list in checks.json; carry it over once.
            let old = file.deletingPathExtension().appendingPathExtension("json")
            if let data = try? Data(contentsOf: old), let saved = try? JSONDecoder().decode([Double].self, from: data) {
                stamps = saved
                rewrite()
                try? FileManager.default.removeItem(at: old)
            }
        }
        // Lines not yet removed from the file are dropped here.
        if let newest = stamps.last { trim(before: abs(newest)) }
    }

    func add(ok: Bool, at date: Date = Date()) {
        let stamp = ok ? date.timeIntervalSince1970 : -date.timeIntervalSince1970
        trim(before: date.timeIntervalSince1970)
        stamps.append(stamp)
        if stamps.count > Self.most { stamps.removeFirst(stamps.count - Self.most) }
        if linesInFile >= stamps.count + Self.spare { rewrite() } else { append(stamp) }
    }

    // Forgets checks older than keepDays, counted back from the given moment.
    private func trim(before now: Double) {
        let oldest = now - Double(Self.keepDays) * 86400
        stamps.removeAll { abs($0) < oldest }
    }

    // That calendar day's checks, newest first.
    func checks(on day: Date, calendar: Calendar = .current) -> [Check] {
        stamps.reversed().compactMap { stamp in
            let at = Date(timeIntervalSince1970: abs(stamp))
            return calendar.isDate(at, inSameDayAs: day) ? Check(at: at, ok: stamp > 0) : nil
        }
    }

    func clear() {
        stamps = []
        rewrite()
    }

    private func append(_ stamp: Double) {
        guard let file else { return }
        guard let handle = try? FileHandle(forWritingTo: file) else {
            rewrite()  // There is no file yet.
            return
        }
        defer { try? handle.close() }
        do {
            try handle.seekToEnd()
            try handle.write(contentsOf: Data("\(stamp)\n".utf8))
            linesInFile += 1
        } catch {
            rewrite()
        }
    }

    private func rewrite() {
        guard let file else { return }
        let text = stamps.map { "\($0)\n" }.joined()
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard (try? Data(text.utf8).write(to: file, options: .atomic)) != nil else { return }
        linesInFile = stamps.count
        rewrites += 1
    }
}

// Pick a day, see every check made on it.
struct CheckHistoryView: View {
    let log: CheckLog
    @State private var day = Date()
    @Environment(\.dismiss) private var dismiss

    // "3 checks, 1 failed"
    static func summary(count: Int, failed: Int) -> String {
        let total = count == 1 ? String(localized: "1 check") : String(localized: "\(count) checks")
        return failed > 0 ? String(localized: "\(total), \(failed) failed") : total
    }

    var body: some View {
        let checks = log.checks(on: day)
        let failed = checks.filter { !$0.ok }.count
        NavigationStack {
            List {
                ScreenTitle("Checks")
                Section {
                    DatePicker("Day", selection: $day,
                               in: Date().addingTimeInterval(-Double(CheckLog.keepDays) * 86400)...Date(),
                               displayedComponents: .date)
                        .datePickerStyle(.graphical)
                }
                Section {
                    if checks.isEmpty {
                        Text("No checks on this day.").detailText()
                    }
                    ForEach(checks) { check in
                        LabeledContent {
                            Text(check.at.formatted(date: .omitted, time: .standard))
                        } label: {
                            Label {
                                Text(check.ok ? String(localized: "Connected") : String(localized: "Failed"))
                            } icon: {
                                Image(systemName: check.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(check.ok ? .green : .red)
                            }
                        }
                    }
                } header: {
                    Text(Self.summary(count: checks.count, failed: failed))
                } footer: {
                    Text("The app checks while it is open. This device keeps \(CheckLog.keepDays) days.")
                }
            }
            .centeredTitleScreen("Checks")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .modifier(DisplayPreferences())
    }
}

// A name on the left, a value on the right, and something small in the middle that lines up from row to row.
struct MiddleRow<Middle: View, Value: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder var middle: Middle
    @ViewBuilder var value: Value
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                middle
                value
            }
        } else {
            HStack(spacing: 8) {
                Text(title).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                middle
                value.lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}
