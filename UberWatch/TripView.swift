import SwiftUI

struct TripView: View {
    @State private var pickup: Place?
    @State private var dropoff: Place?
    @State private var showTrip = false
    @ObservedObject private var locator = Locator.shared
    @ObservedObject private var store = SessionStore.shared

    var body: some View {
        List {
            NavigationLink {
                PlacePicker(title: "Pickup", allowsCurrentLocation: true) { pickup = $0 }
            } label: {
                field("Pickup", pickup?.title ?? "Current location", "circle.fill", .green)
            }
            NavigationLink {
                PlacePicker(title: "Destination", allowsCurrentLocation: false) { dropoff = $0 }
            } label: {
                field("Destination", dropoff?.title ?? "Where to?", "mappin.circle.fill", .red)
            }

            if store.session == nil {
                NavigationLink("Sign in to Uber") { SignInView() }
            } else {
                if let from = pickup ?? currentLocation, let dropoff {
                    NavigationLink("See rides") { RidesView(pickup: from, dropoff: dropoff) }
                } else {
                    Text(dropoff == nil ? "Choose a destination" : "Waiting for location").foregroundStyle(.secondary)
                }
                Button("Trip status") { showTrip = true }
            }
            if store.session != nil { NavigationLink("Uber sign-in") { SignInView() }.font(.footnote) }
        }
        // The browser is the backup: offered after repeated API failures, otherwise reached by a long press here.
        .simultaneousGesture(LongPressGesture(minimumDuration: 1).onEnded { _ in
            Browser.open(pickup: pickup ?? currentLocation, dropoff: dropoff)
        })
        .navigationTitle("Ride")
        .navigationDestination(isPresented: $showTrip) { StatusView() }
        .onChange(of: pickup ?? currentLocation, initial: true) { _, place in Failures.shared.pickup = place }
        .onChange(of: dropoff) { _, place in Failures.shared.dropoff = place }
        .onAppear { locator.refresh() }
    }

    private var currentLocation: Place? {
        locator.coordinate.map { Place(title: "", subtitle: "", latitude: $0.latitude, longitude: $0.longitude) }
    }

    private func field(_ label: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(color)
            VStack(alignment: .leading) {
                Text(label).font(.caption2).foregroundStyle(.secondary)
                Text(value).lineLimit(1)
            }
        }
    }
}
