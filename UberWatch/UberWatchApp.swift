import SwiftUI

@main
struct UberWatchApp: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack { TripView() }.browserOffer()
        }
    }
}
