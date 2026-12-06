import SwiftUI

/// Counts Uber API calls that failed in a row; at three the app offers Uber's web page instead.
@MainActor
final class Failures: ObservableObject {
    static let shared = Failures()
    static let limit = 3

    @Published var offerBrowser = false
    /// The trip being planned, so the browser opens with it filled in.
    var pickup: Place?
    var dropoff: Place?
    @Published private(set) var count = UserDefaults.standard.integer(forKey: "apiFailures") {
        didSet { UserDefaults.standard.set(count, forKey: "apiFailures") }
    }

    /// Runs one API call and records how it ended. Being signed out is not an API failure. Nothing is retried.
    func run<T>(_ call: () async throws -> T) async -> Result<T, UberError> {
        do {
            let value = try await call()
            count = 0
            return .success(value)
        } catch {
            let error = error as? UberError ?? .network
            if case .refused = error { count = 0 } else if error != .signedOut {
                count += 1
                if count == Self.limit { offerBrowser = true }
            }
            return .failure(error)
        }
    }
}

extension View {
    /// Goes on the navigation stack, so the offer shows over whichever screen the failing call came from.
    func browserOffer() -> some View { modifier(BrowserOffer()) }
}

private struct BrowserOffer: ViewModifier {
    @ObservedObject private var failures = Failures.shared

    func body(content: Content) -> some View {
        content.alert("Uber's API failed \(failures.count) times in a row", isPresented: $failures.offerBrowser) {
            Button("Open Uber in browser") { Browser.open(pickup: failures.pickup, dropoff: failures.dropoff) }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Check trip status in the browser before booking again.")
        }
    }
}
