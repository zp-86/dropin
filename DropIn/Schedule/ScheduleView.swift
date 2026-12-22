import RinkData
import SwiftUI

struct OpenSession: Identifiable {
    let session: Session
    let rink: Rink
    var id: String { session.id }
}

struct ScheduleView: View {
    @Environment(AppStore.self) private var store
    @State private var day = Day.today
    @State private var step = 0
    @State private var opened: OpenSession?
    @State private var path: [Rink] = []
    @State private var pan = TimelinePan()

    private struct LoadKey: Equatable {
        let rinks: [Int]
        let day: Day
        let origin: Coordinate
    }

    private var selection: NearbySelection {
        Nearby.select(
            from: store.rinks, origin: store.startPoint.coordinate,
            family: store.scheduleFilter.family, favourites: store.favourites, step: step
        )
    }

    var body: some View {
        @Bindable var store = store
        let selection = selection
        let rows = rows(for: selection.rinks)

        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                HStack {
                    FamilyMenu(filter: $store.scheduleFilter)
                    Spacer(minLength: 12)
                    StartPointButton()
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 6)
                AudiencePills(filter: $store.scheduleFilter)
                    .padding(.top, 6)
                DayStrip(selection: $day)
                    .padding(.top, 14)
                TimelineView(.everyMinute) { context in
                    TimelineBoard(
                        rows: rows,
                        now: Day(context.date) == day ? Toronto.minuteOfDay(context.date) : nil,
                        isPast: day < store.today,
                        pan: pan,
                        openSession: { opened = OpenSession(session: $0, rink: $1) },
                        openRink: { path.append($0) }
                    ) {
                        footer(selection, rows: rows)
                    }
                    .refreshable { await refresh(selection.rinks) }
                }
            }
            .background(Color.black)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: Rink.self) { RinkDetailView(rink: $0) }
        }
        .task(id: LoadKey(rinks: selection.rinks.map(\.id), day: day, origin: store.startPoint.coordinate)) {
            await load(selection.rinks)
        }
        .onChange(of: store.today) { _, today in if day < today { day = today } }
        .onChange(of: store.startPoint) { step = 0 }
        .sheet(item: $opened) { item in
            SessionSheet(session: item.session, rink: item.rink) { path.append(item.rink) }
        }
    }

    private func load(_ rinks: [Rink]) async {
        async let drives: Void = store.updateDriveTimes(for: rinks)
        await store.load(rinks, on: [day])
        await drives
    }

    private func rows(for rinks: [Rink]) -> [TimelineRow] {
        store.sorted(rinks).compactMap { rink in
            let sessions = store.state(of: rink, on: day)?.sessions.filter(store.scheduleFilter.matches) ?? []
            let isFavourite = store.favourites.contains(rink.id)
            guard !sessions.isEmpty || isFavourite else { return nil }
            return TimelineRow(rink: rink, lanes: LanePacker.pack(sessions), state: store.state(of: rink, on: day))
        }
    }

    private func refresh(_ rinks: [Rink]) async {
        await Task {
            async let alerts: Void = store.refreshAlerts(force: true)
            await store.load(rinks, on: [day], force: true)
            await alerts
        }.value
    }

    @ViewBuilder
    private func footer(_ selection: NearbySelection, rows: [TimelineRow]) -> some View {
        let states = selection.rinks.map { store.state(of: $0, on: day) }
        let isLoading = states.contains { state in
            switch state {
            case .loading, nil: true
            default: false
            }
        }
        let failed = states.count { if case .failed = $0 { true } else { false } }
        let empty = selection.rinks.count { rink in
            guard case .loaded = store.state(of: rink, on: day) else { return false }
            return !rows.contains { $0.rink.id == rink.id && !$0.lanes.isEmpty }
        }
        let event = store.scheduleFilter.family.lowercased()

        VStack(alignment: .leading, spacing: 14) {
            if isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Checking rinks").foregroundStyle(Color.muted)
                }
                .font(.subheadline)
            } else if failed > 0 {
                Text(failed == selection.rinks.count
                    ? "Couldn't reach the city's schedule. Check your connection."
                    : "\(failed) rinks didn't load.")
                    .font(.subheadline)
                Button("Try again") { Task { await store.load(selection.rinks, on: [day]) } }
                    .buttonStyle(PillStyle())
            } else if rows.allSatisfy(\.lanes.isEmpty) {
                Text("No matching \(event) at these \(selection.rinks.count) rinks")
                    .font(.headline)
                Text("Try another day, fewer filters, or rinks farther away.")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
            } else if empty > 0 {
                Text("\(empty) other rinks nearby have no matching \(event) this day.")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
            }
            if let next = selection.nextStep {
                Button {
                    step = next
                } label: {
                    Text(selection.nextRadius.map { "Show \(selection.nextCount) more, within \(Int($0)) km" }
                        ?? "Show all \(selection.nextCount) remaining rinks")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillStyle())
                .disabled(isLoading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 4)
        .padding(.bottom, 32)
    }
}
