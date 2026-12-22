import RinkData
import SwiftUI

struct FamilyMenu: View {
    @Environment(AppStore.self) private var store
    @Binding var filter: ActivityFilter

    var body: some View {
        Menu {
            Picker("Event", selection: $filter.family) {
                ForEach(store.families, id: \.self) { Text($0) }
            }
        } label: {
            HStack(spacing: 8) {
                Text(filter.family)
                    .font(.system(.title, weight: .semibold))
                    .tracking(-0.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Image(systemName: "chevron.down")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.muted)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Event: \(filter.family)")
    }
}

struct StartPointButton: View {
    @Environment(AppStore.self) private var store
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Label(store.startPoint.kind == .device ? "Near me" : store.startPoint.name, systemImage: "location.fill")
                .labelStyle(.titleAndIcon)
                .font(.subheadline)
                .foregroundStyle(Color.muted)
                .lineLimit(1)
                .frame(maxWidth: 150, minHeight: 44, alignment: .trailing)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Drive times from \(store.startPoint.name)")
        .sheet(isPresented: $isPresented) { StartPointSheet() }
    }
}

struct AudiencePills: View {
    @Environment(AppStore.self) private var store
    @Binding var filter: ActivityFilter
    @State private var showsFilters = false

    private var extraFilters: Int {
        (filter.supervision == .any ? 0 : 1) + (filter.surfaces.isEmpty ? 0 : 1)
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Button {
                    showsFilters = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "line.3.horizontal.decrease")
                        if extraFilters > 0 { Text("\(extraFilters)") }
                    }
                }
                .buttonStyle(PillStyle(isSelected: extraFilters > 0))
                .accessibilityLabel("More filters")

                ForEach(Activity.sortAudiences(store.audiences[filter.family] ?? []), id: \.self) { audience in
                    let isSelected = filter.audiences.contains(audience)
                    Button(audience) { filter.toggle(audience) }
                        .buttonStyle(PillStyle(isSelected: isSelected))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, Metrics.margin)
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: filter)
        .sheet(isPresented: $showsFilters) { FilterSheet(filter: $filter) }
    }
}

struct DayStrip: View {
    @Environment(AppStore.self) private var store
    @Binding var selection: Day

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(store.horizon) { day in
                    DayButton(day: day, isToday: day == store.today, isSelected: day == selection) { selection = day }
                        .containerRelativeFrame(.horizontal, count: 7, spacing: 0)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 10, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

private struct DayButton: View {
    let day: Day
    let isToday: Bool
    let isSelected: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .callout) private var size: CGFloat = 32

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Text(isToday ? "Today" : day.weekdayName)
                    .font(.caption2)
                    .foregroundStyle(isSelected ? Color.white : Color.muted)
                Text("\(day.day)")
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? Color.black : Color.white)
                    .frame(width: size, height: size)
                    .background(isSelected ? Color.white : Color.clear, in: .circle)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.spoken)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct MessageView: View {
    let title: String
    let detail: String
    var actionTitle: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(Color.muted)
            if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(PillStyle())
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Metrics.margin)
        .padding(.vertical, 12)
    }
}
