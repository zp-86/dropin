import RinkData
import SwiftUI

struct RinksView: View {
    @Environment(AppStore.self) private var store
    @State private var query = ""
    @State private var kind = Kind.all

    private enum Kind: String, CaseIterable {
        case all = "All rinks"
        case outdoor = "Outdoor"
        case indoor = "Indoor"
        case trail = "Skating trails"
    }

    private var visible: [Rink] {
        let text = query.trimmingCharacters(in: .whitespaces)
        return store.sorted(store.rinks.filter { rink in
            let matchesKind = switch kind {
            case .all: true
            case .outdoor: !rink.isIndoor
            case .indoor: rink.isIndoor
            case .trail: rink.surfaces.contains(.trail)
            }
            return matchesKind && (text.isEmpty
                || rink.name.localizedStandardContains(text)
                || rink.address.localizedStandardContains(text))
        })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(visible) { rink in
                        NavigationLink(value: rink) { RinkRow(rink: rink) }
                            .buttonStyle(RowPressStyle())
                    }
                }
                .padding(.bottom, 24)
            }
            .overlay {
                if visible.isEmpty {
                    ContentUnavailableView("No rinks match", systemImage: "magnifyingglass", description: Text("Try part of the name or street."))
                }
            }
            .background(Color.black)
            .navigationTitle("Rinks")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Show", selection: $kind) {
                            ForEach(Kind.allCases, id: \.self) { Text($0.rawValue) }
                        }
                    } label: {
                        Label(kind.rawValue, systemImage: "line.3.horizontal.decrease")
                    }
                }
            }
            .searchable(text: $query, prompt: "Name or street")
            .navigationDestination(for: Rink.self) { RinkDetailView(rink: $0) }
        }
        .task(id: store.startPoint) {
            let nearest = store.rinks.sorted {
                $0.kilometres(from: store.startPoint.coordinate) < $1.kilometres(from: store.startPoint.coordinate)
            }
            await store.updateDriveTimes(for: Array(nearest.prefix(20)))
        }
    }
}

private struct RinkRow: View {
    @Environment(AppStore.self) private var store
    let rink: Rink

    var body: some View {
        HStack(spacing: 12) {
            RinkPhotoView(rink: rink)
                .frame(width: 96, height: 68)
                .clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(rink.name).font(.headline).lineLimit(1)
                    if store.favourites.contains(rink.id) {
                        Image(systemName: "star.fill").font(.caption2).accessibilityLabel("Favourite")
                    }
                }
                Text(rink.address).font(.subheadline).foregroundStyle(Color.muted).lineLimit(1)
                RinkCaption(rink: rink)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Rinks") {
    RinksView()
        .environment(AppStore())
        .preferredColorScheme(.dark)
        .tint(.white)
}
