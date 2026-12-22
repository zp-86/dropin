import MapKit
import RinkData
import SwiftUI

struct RinkDetailView: View {
    @Environment(AppStore.self) private var store
    let rink: Rink
    @State private var family: String?
    @State private var dayCount = 7
    @State private var contact: RinkContact?
    @State private var opened: Session?

    private var days: [Day] { Array(store.horizon.prefix(dayCount)) }

    private var sessions: [Session] {
        days.flatMap { store.state(of: rink, on: $0)?.sessions ?? [] }
    }

    private var families: [String] {
        let present = Set(sessions.map(\.activity.family))
        return store.families.filter(present.contains)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                RinkPhotoView(rink: rink)
                    .frame(height: 380)
                    .backgroundExtensionEffect()
                VStack(alignment: .leading, spacing: 20) {
                    heading
                    if let alert = store.status(of: rink).alert { AlertCard(alert: alert) }
                    actions
                    if rink.publishesSchedule { schedule } else { ownSchedule }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.top, 20)
                .padding(.bottom, 40)
            }
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: .top)
        .background(Color.black)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                let isFavourite = store.favourites.contains(rink.id)
                Button(isFavourite ? "Remove from favourites" : "Add to favourites", systemImage: isFavourite ? "star.fill" : "star") {
                    store.toggleFavourite(rink)
                }
                .sensoryFeedback(.success, trigger: isFavourite)
            }
        }
        .task(id: dayCount) { await store.load([rink], on: days) }
        .task {
            await store.updateDriveTimes(for: [rink])
            contact = await store.contact(for: rink)
        }
        .sheet(item: $opened) { SessionSheet(session: $0, rink: rink) {} }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(rink.name)
                .font(.system(.title, weight: .semibold))
                .tracking(-0.5)
                .accessibilityAddTraits(.isHeader)
            Group {
                Text("\(rink.address), \(store.driveLabel(to: rink)) drive")
                Text(rink.surfaceSummary)
                let extras = rink.amenities.filter { !$0.lowercased().contains("trail") }
                if !extras.isEmpty { Text(extras.joined(separator: ", ")) }
            }
            .font(.callout)
            .foregroundStyle(Color.muted)
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button {
                MKMapItem.openDirections(to: rink)
            } label: {
                Text("Directions").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillStyle(isSelected: true))
            if let url = rink.cityPage {
                Link(destination: url) { Text("City page").frame(maxWidth: .infinity) }
                    .buttonStyle(PillStyle())
            }
            if let phone = contact?.phone, let url = URL(string: "tel:" + phone.filter(\.isNumber)) {
                Link(destination: url) { Text("Call").frame(maxWidth: .infinity) }
                    .buttonStyle(PillStyle())
            }
        }
    }

    private var ownSchedule: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("This arena runs its own schedule").font(.headline)
            Text("The city doesn't publish drop-in times for it. Contact the arena for ice times.")
                .font(.subheadline)
                .foregroundStyle(Color.muted)
        }
    }

    @ViewBuilder
    private var schedule: some View {
        if families.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    Button("Everything") { family = nil }
                        .buttonStyle(PillStyle(isSelected: family == nil))
                    ForEach(families, id: \.self) { name in
                        Button(name) { family = name }
                            .buttonStyle(PillStyle(isSelected: family == name))
                    }
                }
                .padding(.horizontal, Metrics.margin)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Metrics.margin)
        }
        ForEach(days) { day in
            RinkDaySection(day: day, state: store.state(of: rink, on: day), family: family, isClosed: store.status(of: rink).isClosed) {
                opened = $0
            } retry: {
                Task { await store.load([rink], on: [day]) }
            }
        }
        if dayCount < store.horizon.count {
            Button {
                dayCount += 7
            } label: {
                Text("Show the next 7 days").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillStyle())
        }
    }
}

private struct RinkDaySection: View {
    @Environment(AppStore.self) private var store
    let day: Day
    let state: DayState?
    let family: String?
    let isClosed: Bool
    let open: (Session) -> Void
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(day.title(relativeTo: store.today))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.muted)
                .accessibilityAddTraits(.isHeader)
            switch state {
            case .loading, nil:
                ProgressView().frame(minHeight: 50)
            case .failed:
                HStack {
                    Text("Didn't load").font(.subheadline)
                    Spacer()
                    Button("Try again", action: retry).buttonStyle(PillStyle())
                }
            case .unpublished:
                note("No schedule published")
            case .loaded(let schedule):
                let sessions = schedule.sessions.filter { family == nil || $0.activity.family == family }
                if sessions.isEmpty { note(family.map { "No \($0.lowercased())" } ?? "Nothing scheduled") }
                ForEach(sessions) { session in
                    Button { open(session) } label: { SessionRow(session: session, isClosed: isClosed) }
                        .buttonStyle(RowPressStyle())
                }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Color.faded).padding(.vertical, 4)
    }
}

private struct SessionRow: View {
    let session: Session
    let isClosed: Bool

    private var isOver: Bool { session.endDate <= .now }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.activity.title)
                    .font(.callout.weight(.semibold))
                    .strikethrough(isClosed || session.isCancelled)
                Text("\(session.ageLabel), \(session.place.lowercased())\(session.activity.isUnsupervised ? ", unsupervised" : "")")
                    .font(.footnote)
                    .foregroundStyle(isOver ? Color.faded : Color.muted)
            }
            Spacer(minLength: 0)
            Text(session.timeLabel)
                .font(.callout)
                .monospacedDigit()
                .fixedSize()
        }
        .foregroundStyle(isOver || isClosed || session.isCancelled ? Color.faded : Color.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(isOver ? Color.past : Color.card, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
        .accessibilityLabel((isOver ? "Over. " : "") + session.spoken)
    }
}

#Preview("Rink") {
    NavigationStack {
        if let rink = RinkRepository.bundledRinks().first(where: { $0.id == 189 }) {
            RinkDetailView(rink: rink)
        }
    }
    .environment(AppStore())
    .preferredColorScheme(.dark)
    .tint(.white)
}
