import AuthenticationServices

/// Shows Uber's site in the private in-app web view. It needs its own Uber sign-in: the stored `sid`/`csid`
/// are enough for m.uber.com but not for the payments.uber.com frame that checkout depends on.
/// Signing in there also signs in the native client.
/// If that is unavailable, falls back to the sign-in sheet, the only public way to show a web page on watchOS;
/// its callback scheme never fires, so the page stays open until dismissed. The sheet blocks cross-origin
/// frames, so Uber's checkout cannot complete there.
@MainActor
enum Browser {
    private static var session: ASWebAuthenticationSession?

    static func open(_ url: URL) {
        if UberWebViewOpen(url, { cookies in
            let session = cookies.filter { ["sid", "csid"].contains($0.name) }.compactMap(UberSession.Cookie.init)
            guard Set(session.map(\.name)).count == 2 else { return }
            SessionStore.shared.save(UberSession(cookies: session, userAgent: UberSession.defaultUserAgent))
        }) { return }
        let session = ASWebAuthenticationSession(url: url, callback: .customScheme("uberwatch")) { _, _ in }
        session.prefersEphemeralWebBrowserSession = false
        session.start()
        self.session = session
    }

    static func open(pickup: Place?, dropoff: Place?) {
        open(dropoff.map { UberLink.trip(pickup: pickup, dropoff: $0) } ?? URL(string: "https://m.uber.com/")!)
    }
}
