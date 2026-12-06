import Foundation
import Security

/// Holds the Uber sign-in in the watch Keychain.
final class SessionStore: ObservableObject {
    static let shared = SessionStore()

    @Published private(set) var session: UberSession?

    private let service = "com.nathanielherman.uber.session"

    init() {
        session = load()
        #if DEBUG
        if ProcessInfo.processInfo.environment["UBER_FAKE_API"] != nil {
            session = UberSession(cookies: [], userAgent: "test")
        }
        if let pasted = ProcessInfo.processInfo.environment["UBER_TEST_COOKIE"] { _ = signIn(pasted: pasted) }
        #endif
    }

    func save(_ session: UberSession?) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        SecItemDelete(query as CFDictionary)
        if let session, let data = try? JSONEncoder().encode(session) {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(item as CFDictionary, nil)
        }
        DispatchQueue.main.async { self.session = session }
    }

    private func load() -> UberSession? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecReturnData as String: true,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(UberSession.self, from: data)
    }

    /// Accepts anything that contains `sid=...` and `csid=...`: a Cookie header, a "Copy as cURL", or just the two pairs.
    func signIn(pasted: String) -> Bool {
        var cookies: [UberSession.Cookie] = []
        for name in ["sid", "csid"] {
            let pattern = "(?:^|[;\\s'\"])" + name + "=([^;\\s'\"]+)"
            guard let match = try? NSRegularExpression(pattern: pattern).firstMatch(
                in: pasted, range: NSRange(pasted.startIndex..., in: pasted)),
                let range = Range(match.range(at: 1), in: pasted),
                let cookie = HTTPCookie(properties: [
                    .name: name, .value: String(pasted[range]), .domain: ".uber.com", .path: "/", .secure: "TRUE",
                    .expires: Date().addingTimeInterval(180 * 86400),
                ]).flatMap(UberSession.Cookie.init) else { return false }
            cookies.append(cookie)
        }
        save(UberSession(cookies: cookies, userAgent: UberSession.defaultUserAgent))
        return true
    }
}
