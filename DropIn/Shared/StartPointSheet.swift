import MapKit
import RinkData
import SwiftUI

struct StartPointSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [StartPoint] = []
    @State private var searchMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        Task {
                            await store.useCurrentLocation()
                            if store.locationProblem == nil { dismiss() }
                        }
                    } label: {
                        HStack {
                            Label("Use my location", systemImage: "location.fill")
                            Spacer()
                            if store.isLocating {
                                ProgressView()
                            } else if store.startPoint.kind == .device {
                                Image(systemName: "checkmark").fontWeight(.semibold)
                            }
                        }
                    }
                } footer: {
                    Text(store.locationProblem ?? "Rinks are sorted by drive time from here. Apple Maps works out the drive; nothing is sent to us.")
                }

                Section {
                    TextField("Address or place", text: $query)
                        .accessibilityLabel("Address or place")
                        .textContentType(.fullStreetAddress)
                        .submitLabel(.search)
                        .onSubmit { Task { await search() } }
                    ForEach(results, id: \.self) { place in
                        Button(place.name) { choose(place) }
                    }
                } header: {
                    Text("Start somewhere else")
                } footer: {
                    if let searchMessage { Text(searchMessage) }
                }

                Section {
                    LabeledContent("Starting from", value: store.startPoint.name)
                    Link("City of Toronto drop-in skating", destination: Self.cityPage)
                } footer: {
                    Text("Schedules and photos come from the City of Toronto. Drop In is not affiliated with the city. Check alerts before you go, since ice times can change.")
                }
            }
            .foregroundStyle(.white)
            .scrollContentBackground(.hidden)
            .navigationTitle("Start point")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                }
            }
        }
        .presentationBackground(Color.sheet)
    }

    private static let cityPage = URL(
        string: "https://www.toronto.ca/explore-enjoy/parks-recreation/program-activities/ice-snow-activities/public-leisure-skating/"
    )!

    private func choose(_ place: StartPoint) {
        store.startPoint = place
        dismiss()
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        searchMessage = nil
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 43.7, longitude: -79.4),
            span: MKCoordinateSpan(latitudeDelta: 0.8, longitudeDelta: 0.8)
        )
        do {
            let response = try await MKLocalSearch(request: request).start()
            results = response.mapItems.prefix(6).map { item in
                StartPoint(
                    kind: .place,
                    name: item.name ?? item.address?.shortAddress ?? text,
                    coordinate: Coordinate(
                        latitude: item.location.coordinate.latitude, longitude: item.location.coordinate.longitude
                    )
                )
            }
            if results.isEmpty { searchMessage = "No places found for “\(text)”." }
        } catch {
            results = []
            searchMessage = "No places found for “\(text)”. Check the spelling or your connection."
        }
    }
}
