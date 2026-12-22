import RinkData
import SwiftUI

struct RinksView: View {
    @Environment(AppStore.self) private var store
    @State private var query = ""

    private struct Place: Identifiable {
        let rink: Rink
        let kilometres: Double
        var id: Int { rink.id }
        var label: String { String(format: "%.1f km", kilometres) }
    }

    private var visible: [Place] {
        let text = query.trimmingCharacters(in: .whitespaces)
        return store.rinks
            .filter { text.isEmpty || $0.name.localizedStandardContains(text) || $0.address.localizedStandardContains(text) }
            .map { Place(rink: $0, kilometres: $0.kilometres(from: store.startPoint.coordinate)) }
            .sorted { $0.kilometres < $1.kilometres }
    }

    var body: some View {
        let visible = visible
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(visible) { place in
                        NavigationLink(value: place.rink) { RinkRow(rink: place.rink, distance: place.label) }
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
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or street")
            .navigationDestination(for: Rink.self) { RinkDetailView(rink: $0) }
        }
    }
}

private struct RinkRow: View {
    @Environment(AppStore.self) private var store
    let rink: Rink
    let distance: String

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
                RinkCaption(rink: rink, distance: distance)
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
