import RinkData
import SwiftUI

struct FindView: View {
    @Environment(AppStore.self) private var store
    @State private var moment = FindView.nextEvening()
    @State private var step = 0
    @State private var path: [Rink] = []
    @State private var opened: OpenSession?
    @State private var editor: Editor?

    private enum Editor: Int, Identifiable {
        case activity, day, time
        var id: Int { rawValue }
    }

    private struct LoadKey: Equatable {
        let rinks: [Int]
        let day: Day
        let origin: Coordinate
    }

    private struct Match: Identifiable {
        let session: Session
        let rink: Rink
        var id: String { session.id }
    }

    private static func nextEvening() -> Date {
        let evening = Day.today.date(atMinute: 19 * 60)
        return evening > .now ? evening : Day.today.adding(1).date(atMinute: 19 * 60)
    }

    private var day: Day { Day(moment) }
    private var minute: Int { Toronto.minuteOfDay(moment) }

    private var selection: NearbySelection {
        Nearby.select(
            from: store.rinks, origin: store.startPoint.coordinate,
            family: store.findFilter.family, favourites: store.favourites, step: step
        )
    }

    private var activityLabel: String {
        let filter = store.findFilter
        let picked = Activity.sortAudiences(filter.audiences)
        let audience = picked.isEmpty ? "any kind" : picked.count <= 2 ? picked.joined(separator: " or ") : "\(picked.count) kinds"
        let supervision = filter.supervision == .any ? "" : ", \(filter.supervision.rawValue)"
        return "\(filter.family), \(audience)\(supervision)"
    }

    var body: some View {
        @Bindable var store = store
        let selection = selection
        let matches = matches(in: selection.rinks)
        let running = matches.filter { $0.session.isRunning(atMinute: minute) }
        let soon = matches.filter { $0.session.start > minute && $0.session.start <= minute + 90 }

        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Find a time")
                            .font(.system(.title, weight: .semibold))
                            .tracking(-0.5)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        StartPointButton()
                    }
                    .padding(.top, 6)

                    VStack(spacing: 8) {
                        field(activityLabel, label: "Activity", editor: .activity)
                        HStack(spacing: 8) {
                            field(day.shortTitle(relativeTo: store.today), label: "Day", editor: .day)
                            field(ClockTime.label(minute), label: "Time", editor: .time)
                        }
                    }
                    .padding(.top, 10)

                    results(running: running, soon: soon, selection: selection)
                        .padding(.top, 24)
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(Color.black)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: Rink.self) { RinkDetailView(rink: $0) }
        }
        .task(id: LoadKey(rinks: selection.rinks.map(\.id), day: day, origin: store.startPoint.coordinate)) {
            await load(selection.rinks)
        }
        .onChange(of: store.startPoint) { step = 0 }
        .sheet(item: $editor) { editor in
            switch editor {
            case .activity: FilterSheet(filter: $store.findFilter)
            case .day: MomentSheet(title: "Day", moment: $moment, components: .date, days: store.horizon)
            case .time: MomentSheet(title: "Time", moment: $moment, components: .hourAndMinute, days: store.horizon)
            }
        }
        .sheet(item: $opened) { item in
            SessionSheet(session: item.session, rink: item.rink) { path.append(item.rink) }
        }
    }

    private func load(_ rinks: [Rink]) async {
        async let drives: Void = store.updateDriveTimes(for: rinks)
        await store.load(rinks, on: [day])
        await drives
    }

    private func matches(in rinks: [Rink]) -> [Match] {
        store.sorted(rinks).filter { !store.status(of: $0).isClosed }.flatMap { rink in
            (store.state(of: rink, on: day)?.sessions ?? [])
                .filter { store.findFilter.matches($0) && !$0.isCancelled }
                .map { Match(session: $0, rink: rink) }
        }
    }

    private func field(_ text: String, label: String, editor: Editor) -> some View {
        Button {
            self.editor = editor
        } label: {
            Text(text)
                .font(.callout.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .background(Color.card, in: .rect(cornerRadius: 14))
        }
        .buttonStyle(RowPressStyle())
        .accessibilityLabel("\(label): \(text)")
    }

    @ViewBuilder
    private func results(running: [Match], soon: [Match], selection: NearbySelection) -> some View {
        let states = selection.rinks.map { store.state(of: $0, on: day) }
        let isLoading = states.contains { state in
            switch state {
            case .loading, nil: true
            default: false
            }
        }
        let failed = states.count { if case .failed = $0 { true } else { false } }

        LazyVStack(alignment: .leading, spacing: 24) {
            ForEach(running) { match in
                Button {
                    opened = OpenSession(session: match.session, rink: match.rink)
                } label: {
                    MatchCard(session: match.session, rink: match.rink)
                }
                .buttonStyle(RowPressStyle())
            }
            if isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Checking rinks").foregroundStyle(Color.muted)
                }
                .font(.subheadline)
            } else if failed > 0 {
                VStack(alignment: .leading, spacing: 10) {
                    Text(failed == selection.rinks.count
                        ? "Couldn't reach the city's schedule. Check your connection."
                        : "\(failed) rinks didn't load.")
                        .font(.subheadline)
                    Button("Try again") { Task { await store.load(selection.rinks, on: [day]) } }
                        .buttonStyle(PillStyle())
                }
            } else if running.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nothing on at \(ClockTime.label(minute))").font(.headline)
                    Text(soon.isEmpty
                        ? "Try another time, or look at rinks farther away."
                        : "These start within 90 minutes.")
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                }
            }
            if !soon.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Starting soon after")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(soon) { match in
                        Button {
                            opened = OpenSession(session: match.session, rink: match.rink)
                        } label: {
                            MatchRow(session: match.session, rink: match.rink)
                        }
                        .buttonStyle(RowPressStyle())
                    }
                }
            }
            if let next = selection.nextStep {
                Button {
                    step = next
                } label: {
                    Text(selection.nextRadius.map { "Check \(selection.nextCount) more, within \(Int($0)) km" }
                        ?? "Check all \(selection.nextCount) remaining rinks")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillStyle())
                .disabled(isLoading)
            }
        }
    }
}

private struct MatchCard: View {
    @Environment(AppStore.self) private var store
    let session: Session
    let rink: Rink

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RinkPhotoView(rink: rink)
                .frame(height: 176)
                .clipShape(.rect(cornerRadius: 16))
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(rink.name).font(.headline).lineLimit(1)
                    Text("\(session.activity.audience), \(session.timeLabel)")
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                    Text(session.place)
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                }
                Spacer(minLength: 12)
                Text(store.driveLabel(to: rink))
                    .font(.headline)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MatchRow: View {
    @Environment(AppStore.self) private var store
    let session: Session
    let rink: Rink

    var body: some View {
        HStack(spacing: 12) {
            RinkPhotoView(rink: rink)
                .frame(width: 76, height: 54)
                .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(rink.name).font(.headline).lineLimit(1)
                Text("\(session.activity.audience), \(session.timeLabel)")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(store.driveLabel(to: rink)).font(.subheadline).monospacedDigit()
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct MomentSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @Binding var moment: Date
    let components: DatePickerComponents
    let days: [Day]

    private var range: ClosedRange<Date> {
        let first = days.first ?? .today
        let last = days.last ?? first
        return first.start...last.date(atMinute: 1439)
    }

    var body: some View {
        NavigationStack {
            Group {
                if components == .date {
                    DatePicker(title, selection: $moment, in: range, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                } else {
                    DatePicker(title, selection: $moment, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                }
            }
            .labelsHidden()
            .environment(\.timeZone, Toronto.timeZone)
            .environment(\.calendar, Toronto.calendar)
            .padding(.horizontal, Metrics.margin)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                }
            }
        }
        .presentationDetents([components == .date ? .height(480) : .height(320)])
        .presentationBackground(Color.sheet)
    }
}

#Preview("Find") {
    FindView()
        .environment(AppStore())
        .preferredColorScheme(.dark)
        .tint(.white)
}
