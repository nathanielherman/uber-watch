import Foundation

/// An Uber web sign-in: the cookies for uber.com and the User-Agent of the browser that made them.
struct UberSession: Codable, Equatable {
    struct Cookie: Codable, Equatable {
        var name: String
        var value: String
        var domain: String
        var path: String
        var expires: Date?
        var secure: Bool

        init?(_ cookie: HTTPCookie) {
            let domain = cookie.domain.lowercased()
            guard domain == "uber.com" || domain.hasSuffix(".uber.com") else { return nil }
            name = cookie.name
            value = cookie.value
            self.domain = cookie.domain
            path = cookie.path
            expires = cookie.expiresDate
            secure = cookie.isSecure
        }

        var httpCookie: HTTPCookie? {
            var properties: [HTTPCookiePropertyKey: Any] = [.name: name, .value: value, .domain: domain, .path: path]
            if let expires { properties[.expires] = expires }
            if secure { properties[.secure] = "TRUE" }
            return HTTPCookie(properties: properties)
        }
    }

    var cookies: [Cookie]
    var userAgent: String

    /// Uber's site answers a desktop browser; the session cookies are not tied to the browser that made them.
    static let defaultUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Safari/537.36"
}
