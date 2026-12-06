import AuthenticationServices

/// watchOS has no web view; the sign-in sheet is the only way to show a web page.
/// The callback scheme never fires, so the page stays open until dismissed.
@MainActor
enum Browser {
    private static var session: ASWebAuthenticationSession?

    static func open(_ url: URL) {
        let session = ASWebAuthenticationSession(url: url, callback: .customScheme("uberwatch")) { _, _ in }
        session.prefersEphemeralWebBrowserSession = false
        session.start()
        self.session = session
    }

    static func open(pickup: Place?, dropoff: Place?) {
        open(dropoff.map { UberLink.trip(pickup: pickup, dropoff: $0) } ?? URL(string: "https://m.uber.com/")!)
    }
}
