import SwiftUI

// When the app asked the server, and whether it got through. Kept on this device for 30 days.
final class CheckLog {
    struct Check: Identifiable, Equatable {
        let at: Date
        let ok: Bool
        var id: Date { at }
    }

    static let keepDays = 30
    static let most = 20_000
    static let standard = CheckLog(file: URL.applicationSupportDirectory.appendingPathComponent("checks.json"))

    private let file: URL?  // nil: only in memory.
    private var stamps: [Double]  // Seconds since 1970; below zero for a check that failed.

    init(file: URL?) {
        self.file = file
        stamps = file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([Double].self, from: $0) } ?? []
    }

    func add(ok: Bool, at date: Date = Date()) {
        let oldest = date.timeIntervalSince1970 - Double(Self.keepDays) * 86400
        stamps.removeAll { abs($0) < oldest }
        stamps.append(ok ? date.timeIntervalSince1970 : -date.timeIntervalSince1970)
        if stamps.count > Self.most { stamps.removeFirst(stamps.count - Self.most) }
        save()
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
        save()
    }

    private func save() {
        guard let file, let data = try? JSONEncoder().encode(stamps) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}

// Pick a day, see every check made on it.
struct CheckHistoryView: View {
    let log: CheckLog
    @State private var day = Date()
    @Environment(\.dismiss) private var dismiss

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
                                Text(check.ok ? "Connected" : "Failed")
                            } icon: {
                                Image(systemName: check.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(check.ok ? .green : .red)
                            }
                        }
                    }
                } header: {
                    Text(checks.count == 1 ? "1 check" : "\(checks.count) checks" + (failed > 0 ? ", \(failed) failed" : ""))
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
    let title: String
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
