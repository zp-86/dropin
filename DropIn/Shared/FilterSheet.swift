import RinkData
import SwiftUI

struct FilterSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Binding var filter: ActivityFilter

    private var options: [String] {
        Activity.sortAudiences(store.audiences[filter.family] ?? [])
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Event", selection: $filter.family) {
                        ForEach(store.families, id: \.self) { Text($0) }
                    }
                }
                Section {
                    ForEach(options, id: \.self) { audience in
                        SelectionRow(title: audience, isSelected: filter.audiences.contains(audience)) {
                            filter.toggle(audience)
                        }
                    }
                } header: {
                    Text("Who it's for")
                } footer: {
                    Text(filter.audiences.isEmpty ? "Nothing picked, so every kind is shown." : "Showing only what you picked.")
                }
                Section("Supervision") {
                    Picker("Supervision", selection: $filter.supervision) {
                        Text("Any").tag(Supervision.any)
                        Text("Supervised").tag(Supervision.supervised)
                        Text("Unsupervised").tag(Supervision.unsupervised)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                Section("Ice") {
                    ForEach(Surface.allCases, id: \.self) { surface in
                        SelectionRow(title: surface.label, isSelected: filter.surfaces.contains(surface)) {
                            if filter.surfaces.contains(surface) {
                                filter.surfaces.remove(surface)
                            } else {
                                filter.surfaces.insert(surface)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear") {
                        filter.audiences = []
                        filter.supervision = .any
                        filter.surfaces = []
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.sheet)
    }
}

private struct SelectionRow: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(.white)
                Spacer()
                if isSelected { Image(systemName: "checkmark").fontWeight(.semibold) }
            }
            .contentShape(.rect)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
