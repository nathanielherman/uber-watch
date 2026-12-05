import MapKit
import SwiftUI

struct PlacePicker: View {
    let title: String
    let allowsCurrentLocation: Bool
    let onPick: (Place?) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var search = AddressSearch()
    @State private var text = ""
    @State private var recents = RecentPlaces.load()

    var body: some View {
        List {
            TextField("Address or place", text: $text)
                .textContentType(.fullStreetAddress)
                .onChange(of: text) { _, value in search.update(value) }

            if allowsCurrentLocation && text.isEmpty {
                Button {
                    finish(nil)
                } label: {
                    Label("Current location", systemImage: "location.fill")
                }
            }

            if text.isEmpty {
                if !recents.isEmpty {
                    Section("Recent") {
                        ForEach(recents) { place in
                            Button { finish(place) } label: { row(place.title, place.subtitle) }
                        }
                    }
                }
            } else {
                ForEach(search.suggestions, id: \.self) { suggestion in
                    Button {
                        Task {
                            if let place = await search.resolve(suggestion) { finish(place) }
                        }
                    } label: {
                        row(suggestion.title, suggestion.subtitle)
                    }
                }
            }
        }
        .navigationTitle(title)
    }

    private func row(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading) {
            Text(title).lineLimit(1)
            if !subtitle.isEmpty {
                Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private func finish(_ place: Place?) {
        if let place { RecentPlaces.add(place) }
        onPick(place)
        dismiss()
    }
}
