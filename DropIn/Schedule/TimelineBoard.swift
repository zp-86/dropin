import Observation
import RinkData
import SwiftUI

struct TimelineRow: Identifiable {
    let rink: Rink
    let lanes: [[Session]]
    let state: DayState?
    var id: Int { rink.id }
}

@Observable
final class TimelinePan {
    var x: CGFloat = 0
    @ObservationIgnored var hasPositioned = false
}

struct TimelineBoard<Footer: View>: View {
    let rows: [TimelineRow]
    let now: Int?
    let isPast: Bool
    let pan: TimelinePan
    let openSession: (Session, Rink) -> Void
    let openRink: (Rink) -> Void
    @ViewBuilder let footer: Footer

    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = ScrollPosition(edge: .leading)
    @State private var width: CGFloat = 0

    private var firstHour: Int {
        min(8, (rows.flatMap(\.lanes).joined().map(\.start).min() ?? 480) / 60)
    }

    private var lastHour: Int {
        max(23, ((rows.flatMap(\.lanes).joined().map(\.end).max() ?? 1380) + 59) / 60)
    }

    private var contentWidth: CGFloat {
        CGFloat(lastHour - firstHour) * Metrics.hourWidth + Metrics.margin * 2
    }

    private func offset(ofMinute minute: Int) -> CGFloat {
        Metrics.margin + (CGFloat(minute) / 60 - CGFloat(firstHour)) * Metrics.hourWidth
    }

    var body: some View {
        VStack(spacing: 0) {
            TimeRuler(firstHour: firstHour, lastHour: lastHour, pan: pan)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScrollView(.horizontal) {
                        lanes
                    }
                    .scrollPosition($position)
                    .scrollIndicators(.hidden)
                    .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in pan.x = x }
                    footer
                }
            }
            .scrollIndicators(.hidden)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: width, initial: true) { positionOnce() }
        .onChange(of: rows.isEmpty) { positionOnce() }
    }

    private var lanes: some View {
        VStack(alignment: .leading, spacing: 26) {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 10) {
                    RinkRowHeader(rink: row.rink) { openRink(row.rink) }
                        .frame(width: max(0, width), alignment: .leading)
                        .background(Color.black)
                        .visualEffect { content, proxy in
                            content.offset(x: -proxy.frame(in: .scrollView(axis: .horizontal)).minX)
                        }
                        .zIndex(1)
                    if row.lanes.isEmpty {
                        QuietLane(state: row.state)
                            .frame(width: max(0, width), alignment: .leading)
                            .visualEffect { content, proxy in
                                content.offset(x: -proxy.frame(in: .scrollView(axis: .horizontal)).minX)
                            }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(row.lanes.indices, id: \.self) { index in
                            lane(row.lanes[index], rink: row.rink)
                        }
                    }
                    .background(alignment: .topLeading) { gaps(in: row) }
                    .overlay(alignment: .topLeading) {
                        OffscreenHint(spans: spans(of: row), width: width, pan: pan) { scroll(to: $0) }
                            .visualEffect { content, proxy in
                                content.offset(x: -proxy.frame(in: .scrollView(axis: .horizontal)).minX)
                            }
                    }
                }
            }
        }
        .padding(.bottom, 26)
        .frame(width: max(contentWidth, width), alignment: .leading)
        .background(alignment: .topLeading) {
            if let now, now >= firstHour * 60, now <= lastHour * 60 {
                Color.faded
                    .frame(width: 1)
                    .offset(x: offset(ofMinute: now))
                    .accessibilityHidden(true)
            }
        }
    }

    private func lane(_ sessions: [Session], rink: Rink) -> some View {
        let isClosed = store.status(of: rink).isClosed
        return ZStack(alignment: .topLeading) {
            ForEach(sessions) { session in
                SessionBlock(
                    session: session,
                    width: CGFloat(session.end - session.start) / 60 * Metrics.hourWidth - 3,
                    isOver: isPast || (now.map { session.end <= $0 } ?? false),
                    isClosed: isClosed || session.isCancelled
                ) { openSession(session, rink) }
                    .offset(x: offset(ofMinute: session.start))
            }
        }
    }

    private func gaps(in row: TimelineRow) -> some View {
        let sessions = store.status(of: row.rink).isClosed || isPast ? [] : Array(row.lanes.joined())
        return ZStack(alignment: .topLeading) {
            ForEach(OpenGap.find(in: sessions, from: firstHour * 60)) { gap in
                let start = gap.start == firstHour * 60 ? 0 : offset(ofMinute: gap.start)
                GapLine(
                    next: gap.next,
                    width: offset(ofMinute: gap.end) - start - 3,
                    isOver: now.map { gap.end <= $0 } ?? false
                ) { scroll(to: span(of: gap.next)) }
                    .offset(x: start)
            }
        }
    }

    private func span(of session: Session) -> SessionSpan {
        SessionSpan(label: session.timeLabel, start: offset(ofMinute: session.start), end: offset(ofMinute: session.end))
    }

    private func spans(of row: TimelineRow) -> [SessionSpan] {
        row.lanes.joined().map(span)
    }

    private func scroll(to span: SessionSpan) {
        let target = (span.start + span.end - width) / 2
        withAnimation(reduceMotion ? nil : .smooth) {
            position.scrollTo(x: min(max(0, target), max(0, contentWidth - width)))
        }
    }

    private func positionOnce() {
        guard width > 0, !rows.isEmpty, !pan.hasPositioned else { return }
        pan.hasPositioned = true
        let start = now.map { $0 - 75 } ?? 16 * 60
        position.scrollTo(x: min(max(0, offset(ofMinute: start)), max(0, contentWidth - width)))
    }
}

private struct SessionSpan {
    let label: String
    let start: CGFloat
    let end: CGFloat
}

private struct OffscreenHint: View {
    let spans: [SessionSpan]
    let width: CGFloat
    let pan: TimelinePan
    let action: (SessionSpan) -> Void
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 44

    var body: some View {
        if let last = spans.max(by: { $0.end < $1.end }), last.end <= pan.x + Metrics.margin, width > 0 {
            Button { action(last) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").imageScale(.small)
                    Text("Last \(last.label)").monospacedDigit()
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.muted)
                .frame(height: height)
                .padding(.horizontal, Metrics.margin)
                .background(Color.black)
            }
            .buttonStyle(RowPressStyle())
            .accessibilityHint("Moves the timeline to this session")
        }
    }
}

private struct GapLine: View {
    let next: Session
    let width: CGFloat
    let isOver: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 44
    @ScaledMetric(relativeTo: .footnote) private var labelRoom: CGFloat = 124

    var body: some View {
        let width = max(0, width)
        ZStack(alignment: .leading) {
            DottedLine()
                .stroke(Color.white.opacity(isOver ? 0.2 : 0.6), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.01, 7]))
                .frame(height: 2)
                .padding(.horizontal, 8)
                .accessibilityHidden(true)
            if !isOver, width >= labelRoom {
                Button(action: action) {
                    Text("Next \(ClockTime.label(next.start))")
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .frame(height: height)
                        .background(Color.black)
                }
                .buttonStyle(RowPressStyle())
                .accessibilityHint("Moves the timeline to this session")
                .visualEffect { content, proxy in
                    let x = proxy.frame(in: .scrollView(axis: .horizontal)).minX
                    let room = max(0, width - proxy.size.width)
                    return content.offset(x: min(max(0, 12 - x), room))
                }
            }
        }
        .frame(width: width, height: height, alignment: .leading)
    }
}

private nonisolated struct DottedLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

private struct TimeRuler: View {
    let firstHour: Int
    let lastHour: Int
    let pan: TimelinePan

    var body: some View {
        Color.clear
            .frame(height: 34)
            .overlay(alignment: .leading) {
                ZStack(alignment: .leading) {
                    ForEach(firstHour...lastHour, id: \.self) { hour in
                        Text(ClockTime.label(hour * 60))
                            .font(.caption)
                            .foregroundStyle(Color.muted)
                            .fixedSize()
                            .frame(width: Metrics.hourWidth)
                            .offset(x: Metrics.margin + (CGFloat(hour - firstHour) - 0.5) * Metrics.hourWidth)
                    }
                }
                .offset(x: -pan.x)
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

struct RinkRowHeader: View {
    @Environment(AppStore.self) private var store
    let rink: Rink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RinkPhotoView(rink: rink)
                    .frame(width: 76, height: 54)
                    .clipShape(.rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(rink.name).font(.headline).lineLimit(1)
                        if store.favourites.contains(rink.id) {
                            Image(systemName: "star.fill")
                                .font(.caption2)
                                .accessibilityLabel("Favourite")
                        }
                    }
                    RinkCaption(rink: rink)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Metrics.margin)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityHint("Opens the rink's full schedule")
    }
}

struct RinkCaption: View {
    @Environment(AppStore.self) private var store
    let rink: Rink

    var body: some View {
        let status = store.status(of: rink)
        HStack(spacing: 0) {
            Text("\(store.driveLabel(to: rink)), \(rink.shortSurface)")
                .foregroundStyle(Color.muted)
            switch status {
            case .closed: Text(", closed").foregroundStyle(Color.closed)
            case .partlyClosed: Text(", partly closed").foregroundStyle(Color.closed)
            case .notice: Text(", notice").foregroundStyle(Color.white)
            case .open: EmptyView()
            }
        }
        .font(.subheadline)
        .lineLimit(1)
    }
}

private struct QuietLane: View {
    let state: DayState?

    var body: some View {
        Text(message)
            .font(.footnote)
            .foregroundStyle(Color.faded)
            .padding(.horizontal, Metrics.margin)
            .frame(minHeight: 30, alignment: .leading)
    }

    private var message: String {
        switch state {
        case .loading, nil: "Checking schedule"
        case .loaded: "Nothing matching this day"
        case .unpublished: "Runs its own schedule"
        case .failed: "Schedule didn't load"
        }
    }
}

private struct SessionBlock: View {
    let session: Session
    let width: CGFloat
    let isOver: Bool
    let isClosed: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 44

    private static let inset: CGFloat = 8

    private var time: String {
        width < 112
            ? ClockTime.label(session.start, showsPeriod: false) + "–" + ClockTime.label(session.end, showsPeriod: false)
            : session.timeLabel
    }

    private var fill: Color {
        if isOver || isClosed { return .past }
        return session.activity.group == .general ? .general : .white
    }

    private var title: String {
        let audience = session.activity.audience
        return audience == Activity.general && session.ageLabel != "All ages" ? "\(audience) \(session.ageLabel)" : audience
    }

    private var ink: Color {
        if isOver || isClosed { return .faded }
        return session.activity.group == .general ? .white : .black
    }

    var body: some View {
        let width = width
        let inset = Self.inset
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .strikethrough(isClosed)
                Text(time)
                    .font(.caption)
                    .monospacedDigit()
            }
            .lineLimit(1)
            .modifier(CappedWidth(limit: max(0, width - inset * 2)))
            .visualEffect { content, proxy in
                let x = proxy.frame(in: .scrollView(axis: .horizontal)).minX
                let room = max(0, width - inset * 2 - proxy.size.width)
                return content.offset(x: min(max(0, inset - x), room))
            }
            .padding(.horizontal, inset)
            .frame(width: max(24, width), height: height, alignment: .leading)
            .foregroundStyle(ink)
            .background(fill)
            .clipShape(.rect(cornerRadius: 12))
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(RowPressStyle())
        .accessibilityLabel((isClosed ? "Closed. " : isOver ? "Over. " : "") + session.spoken)
    }
}

private struct CappedWidth: ViewModifier {
    let limit: CGFloat

    func body(content: Content) -> some View {
        CappedLayout(limit: limit) { content }
    }
}

private nonisolated struct CappedLayout: Layout {
    let limit: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        let ideal = view.sizeThatFits(.unspecified)
        return CGSize(width: min(ideal.width, limit), height: ideal.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
