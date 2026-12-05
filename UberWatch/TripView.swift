import AuthenticationServices
import SwiftUI

struct TripView: View {
    @State private var pickup: Place?
    @State private var dropoff: Place?
    @ObservedObject private var locator = Locator.shared
    @State private var session: ASWebAuthenticationSession?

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
            Button("Open Uber") {
                if let dropoff { open(UberLink.trip(pickup: pickup ?? currentLocation, dropoff: dropoff)) }
            }
                .disabled(dropoff == nil)
                .listRowBackground(Color.white.opacity(dropoff == nil ? 0.15 : 1).clipShape(Capsule()))
                .foregroundStyle(dropoff == nil ? .gray : .black)
                .frame(maxWidth: .infinity)
            Button("Uber home / trip status") { open(URL(string: "https://m.uber.com/")!) }
                .font(.footnote)
        }
        .navigationTitle("Ride")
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

    /// watchOS has no web view; the sign-in sheet is the only way to show a web page.
    /// The callback scheme never fires, so the page stays open until dismissed.
    private func open(_ url: URL) {
        let session = ASWebAuthenticationSession(url: url, callback: .customScheme("uberwatch")) { _, _ in }
        session.prefersEphemeralWebBrowserSession = false
        session.start()
        self.session = session
    }
}
