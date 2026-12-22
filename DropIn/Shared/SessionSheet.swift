import MapKit
import RinkData
import SwiftUI

struct SessionSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let session: Session
    let rink: Rink
    var openRink: (() -> Void)?

    private var leaveBy: String? {
        guard let drive = store.driveMinutes[rink.id] else { return nil }
        let departure = session.startDate.addingTimeInterval(-Double(drive) * 60)
        guard departure > .now, !store.status(of: rink).isClosed, !session.isCancelled else { return nil }
        return ClockTime.label(session.start - drive)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.activity.title)
                        .font(.title2.weight(.semibold))
                    Text("\(session.day.title(relativeTo: store.today)), \(session.timeLabel)")
                        .font(.title3)
                        .foregroundStyle(Color.muted)
                }

                if let alert = store.status(of: rink).alert {
                    AlertCard(alert: alert)
                }

                VStack(spacing: 0) {
                    row("Rink", rink.name)
                    row("Address", rink.address)
                    row("Ages", session.ageLabel)
                    row("Ice", session.place)
                    if let pad = session.pad, pad != "Ice Rink" { row("Pad", pad) }
                    row("Supervision", session.activity.isUnsupervised ? "Unsupervised" : "Supervised")
                    row("Drive", store.driveLabel(to: rink))
                    if let leaveBy { row("Leave by", leaveBy) }
                }

                HStack(spacing: 10) {
                    Button {
                        MKMapItem.openDirections(to: rink)
                    } label: {
                        Text("Directions").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillStyle(isSelected: true))
                    if let openRink {
                        Button {
                            dismiss()
                            openRink()
                        } label: {
                            Text("Rink schedule").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillStyle())
                    }
                }
            }
            .padding(Metrics.margin)
            .padding(.top, 12)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.sheet)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label).foregroundStyle(Color.muted)
            Spacer(minLength: 0)
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.callout)
        .padding(.vertical, 11)
        .overlay(alignment: .bottom) { Color.white.opacity(0.1).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}

struct AlertCard: View {
    let alert: RinkAlert

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(alert.isClosed ? "Closed" : "Notice")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(alert.isClosed ? Color.closed : Color.white)
            Text(alert.message)
                .font(.subheadline)
            if let day = alert.postedDay {
                Text("Posted \(day.shortTitle(relativeTo: .today))")
                    .font(.footnote)
                    .foregroundStyle(Color.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.card, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
