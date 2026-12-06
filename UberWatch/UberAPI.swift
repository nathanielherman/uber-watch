import Foundation

/// Why an Uber call failed. Messages are fixed; Uber's own error text is never shown or logged.
enum UberError: Error, Equatable {
    case signedOut
    case blocked
    case changed
    case network
    case refused(String)
    /// A booking or cancellation that may have reached Uber. Never retried automatically.
    case outcomeUnknown

    var message: String {
        switch self {
        case .signedOut: return "Signed out of Uber. Paste a fresh session under Uber sign-in."
        case .blocked: return "Uber is rate limiting or challenging this session."
        case .changed: return "Uber's API has changed."
        case .network: return "Couldn't reach Uber."
        case .refused(let code): return "Uber refused the request (\(code))."
        case .outcomeUnknown: return "Unknown whether Uber accepted it. Check trip status before trying again."
        }
    }
}

struct UberPlace: Hashable {
    var addressLine1: String
    var addressLine2: String
    var latitude: Double
    var longitude: Double
    var id = ""
    var provider = ""
    var source = "SEARCH"

    init(_ place: Place) {
        addressLine1 = place.title
        addressLine2 = place.subtitle
        latitude = place.latitude
        longitude = place.longitude
    }

    var coordinate: [String: Any] { ["latitude": latitude, "longitude": longitude] }

    var location: [String: Any] {
        ["addressLine1": addressLine1, "addressLine2": addressLine2, "coordinate": coordinate,
         "id": id, "provider": provider, "source": source]
    }
}

struct Payment: Hashable {
    var methodID: String
    var methodName: String
    var methodType: String
    var profileUUID: String
    let profileType = "Personal"

    var quoteFields: [String: Any] {
        ["paymentProfileUUID": methodID, "profileType": profileType, "profileUUID": profileUUID]
    }
}

struct RideOption: Identifiable, Hashable {
    var id: String
    var name: String
    var fare: String
    var fareE5: Int?
    var eta: String
    var capacity: Int
    var meta: String
    var vehicleViewID: Int
    var vehicleDescription: String
    var is3p: Bool
}

struct ActiveTrip: Equatable {
    var uuid: String
    var status: String
    var title: String
    var subtitle: String
    var eta: String
    var driver: String
    var vehicle: String
    var plate: String
    var pin: String
    var fare: String
    var cancelable: Bool
}

/// Uber's rider web GraphQL API, ported from benjamin-di/uber-mcp-server (docs/uber-web-api.md).
actor UberAPI {
    static let shared = UberAPI()

    private static let origin = "https://m.uber.com"
    private static let operations: Set<String> = ["CurrentUser", "Products", "GetStatus", "TripRequest", "TripCancel"]
    private static var endpoint: URL {
        #if DEBUG
        // Simulator tests point the app at a local fake Uber.
        if let fake = ProcessInfo.processInfo.environment["UBER_FAKE_API"] { return URL(string: fake)! }
        #endif
        return URL(string: origin + "/go/graphql")!
    }
    private static let moneyOperations: Set<String> = ["TripRequest", "TripCancel"]

    private let documents: [String: String]
    private let noRedirects = NoRedirects()
    private var urlSession: URLSession?
    private var loaded: UberSession?
    private var lastCall = Date.distantPast
    private var payment: Payment?

    init() {
        let url = Bundle.main.url(forResource: "operations", withExtension: "json")!
        let json = try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        documents = json["operations"] as! [String: String]
    }

    // MARK: Transport

    private func transport() throws -> (URLSession, UberSession) {
        guard let session = SessionStore.shared.session else { throw UberError.signedOut }
        if let urlSession, loaded == session { return (urlSession, session) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.httpCookieAcceptPolicy = .always
        session.cookies.compactMap(\.httpCookie).forEach { configuration.httpCookieStorage?.setCookie($0) }
        let made = URLSession(configuration: configuration, delegate: noRedirects, delegateQueue: nil)
        urlSession = made
        loaded = session
        payment = nil
        return (made, session)
    }

    /// Uber renews short-lived cookies on each answer; keep them.
    private func keepRenewedCookies(_ urlSession: URLSession, _ session: UberSession) {
        let cookies = (urlSession.configuration.httpCookieStorage?.cookies ?? []).compactMap(UberSession.Cookie.init)
        guard !cookies.isEmpty else { return }
        let renewed = UberSession(cookies: cookies, userAgent: session.userAgent)
        if Set(renewed.cookies.map { "\($0.name)=\($0.value)" }) != Set(session.cookies.map { "\($0.name)=\($0.value)" }) {
            loaded = renewed
            SessionStore.shared.save(renewed)
        }
    }

    private func graphql(_ operation: String, _ variables: [String: Any] = [:], money: Bool = false) async throws -> [String: Any] {
        guard Self.operations.contains(operation), let document = documents[operation],
              Self.moneyOperations.contains(operation) == money else { throw UberError.changed }
        let (urlSession, session) = try transport()

        let wait = 1 - Date().timeIntervalSince(lastCall)
        if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
        lastCall = Date()

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        for (field, value) in [
            "Accept": "application/json", "Accept-Language": "en", "Content-Type": "application/json",
            "Origin": Self.origin, "Referer": Self.origin + "/", "User-Agent": session.userAgent, "x-csrf-token": "x",
        ] { request.setValue(value, forHTTPHeaderField: field) }
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["operationName": operation, "query": document, "variables": variables])

        let data: Data, response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw money ? UberError.outcomeUnknown : UberError.network
        }
        guard let http = response as? HTTPURLResponse else { throw money ? UberError.outcomeUnknown : UberError.network }
        keepRenewedCookies(urlSession, session)

        let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let errors = body?["errors"] as? [[String: Any]] ?? []
        let codes = errors.compactMap { ($0["extensions"] as? [String: Any])?["code"] as? String }.map { $0.lowercased() }
        let challenged = body == nil && String(decoding: data.prefix(4096), as: UTF8.self).lowercased().contains("challenge")

        if http.statusCode == 429 || challenged { throw UberError.blocked }
        if http.statusCode == 401 || http.statusCode == 403 || (300..<400).contains(http.statusCode)
            || codes.contains(where: { $0 == "unauthorized" || $0 == "unauthenticated" }) {
            throw UberError.signedOut
        }
        if codes.contains(where: { $0.contains("validation") || $0.contains("parse") }) { throw UberError.changed }
        guard (200..<300).contains(http.statusCode), errors.isEmpty, let result = body?["data"] as? [String: Any] else {
            if money { throw UberError.outcomeUnknown }
            throw http.statusCode >= 500 ? UberError.network : UberError.changed
        }
        return result
    }

    // MARK: Reads

    func defaultPayment() async throws -> Payment {
        if let payment { return payment }
        let user = try await graphql("CurrentUser")["currentUser"] as? [String: Any]
        guard let user else { throw UberError.changed }
        let methods = (user["paymentProfiles"] as? [[String: Any]] ?? []).filter { $0["uuid"] is String }
        let selected = user["lastSelectedPaymentProfileUuid"] as? String
        let profiles = user["profiles"] as? [[String: Any]] ?? []
        guard let method = methods.first(where: { $0["uuid"] as? String == selected }) ?? methods.first,
              let profile = profiles.first(where: { $0["type"] as? String == "Personal" }),
              let profileUUID = profile["uuid"] as? String else { throw UberError.refused("no payment method") }
        let type = method["tokenType"] as? String ?? ""
        let found = Payment(
            methodID: method["uuid"] as! String,
            methodName: (method["displayable"] as? [String: Any])?["displayName"] as? String ?? type,
            methodType: type, profileUUID: profileUUID)
        payment = found
        return found
    }

    func options(pickup: UberPlace, dropoff: UberPlace) async throws -> [RideOption] {
        let pay = try await defaultPayment()
        var variables: [String: Any] = [
            "pickup": pickup.coordinate, "destinations": [dropoff.coordinate],
            "includeRecommended": false, "isHcv": false,
            "payment": pay.quoteFields.merging(["uberCashToggleOn": false]) { a, _ in a },
        ]
        variables.merge(pay.quoteFields) { a, _ in a }
        let products = try await graphql("Products", variables)["products"] as? [String: Any]
        guard let tiers = products?["tiers"] as? [[String: Any]] else { throw UberError.changed }
        var seen = Set<String>()
        var out: [RideOption] = []
        for product in tiers.flatMap({ $0["products"] as? [[String: Any]] ?? [] }) {
            guard let uuid = product["productUuid"] as? String, seen.insert(uuid).inserted,
                  let fare = (product["fares"] as? [[String: Any]])?.first,
                  let meta = fare["meta"] as? String, let text = fare["fare"] as? String,
                  text.lowercased() != "select time",
                  let viewID = (product["id"] as? Int) ?? (product["id"] as? String).flatMap(Int.init) else { continue }
            out.append(RideOption(
                id: uuid, name: product["displayName"] as? String ?? "Ride", fare: text,
                fareE5: (fare["fareAmountE5"] as? NSNumber)?.intValue,
                eta: product["etaStringShort"] as? String ?? "",
                capacity: fare["capacity"] as? Int ?? 1, meta: meta, vehicleViewID: viewID,
                vehicleDescription: product["description"] as? String ?? "", is3p: product["is3p"] as? Bool ?? false))
        }
        return out
    }

    func activeTrip() async throws -> ActiveTrip? {
        let status = try await graphql("GetStatus", ["latitude": 0, "longitude": 0])["status"] as? [String: Any]
        guard let status, status["clientStatus"] != nil else { throw UberError.changed }
        guard let trip = status["trip"] as? [String: Any], let uuid = trip["uuid"] as? String, !uuid.isEmpty else { return nil }
        let message = trip["statusMessage"] as? [String: Any]
        let driver = trip["driver"] as? [String: Any]
        let vehicle = trip["vehicle"] as? [String: Any]
        let car = [vehicle?["colorTranslatedName"], vehicle?["make"], vehicle?["model"]]
            .compactMap { $0 as? String }.joined(separator: " ")
        return ActiveTrip(
            uuid: uuid, status: trip["clientStatus"] as? String ?? "",
            title: message?["title"] as? String ?? "", subtitle: message?["subtitle"] as? String ?? "",
            eta: trip["etaStringShort"] as? String ?? "", driver: driver?["name"] as? String ?? "",
            vehicle: car, plate: vehicle?["licensePlate"] as? String ?? "",
            pin: (trip["pinVerification"] as? [String: Any])?["pin"] as? String ?? "",
            fare: trip["fareString"] as? String ?? "", cancelable: trip["cancelable"] as? Bool ?? false)
    }

    // MARK: Money. Each is sent once; an unclear answer is `outcomeUnknown` and is never retried here.

    /// Books `option` only if a fresh quote is no dearer than the one the person approved; otherwise returns the new quote.
    func request(_ option: RideOption, pickup: UberPlace, dropoff: UberPlace) async throws -> RideOption? {
        guard try await activeTrip() == nil else { throw UberError.refused("a ride is already active") }
        let pay = try await defaultPayment()
        guard let fresh = try await options(pickup: pickup, dropoff: dropoff).first(where: { $0.id == option.id }) else {
            throw UberError.refused("no longer offered")
        }
        guard let approved = option.fareE5, let now = fresh.fareE5, now <= approved else { return fresh }
        let answer = try await graphql("TripRequest", [
            "capacity": fresh.capacity, "destinations": [dropoff.location], "locationSource": "SEARCH",
            "meta": fresh.meta, "origin": ["location": pickup.location],
            "payment": [
                "paymentMethodDisplayName": pay.methodName, "paymentProfileUUID": pay.methodID,
                "profileTokenType": pay.methodType, "profileType": pay.profileType,
                "profileUUID": pay.profileUUID, "useCredits": false,
            ],
            "type": "ON_DEMAND",
            "vehicleView": ["description": fresh.vehicleDescription, "id": fresh.vehicleViewID, "is3p": fresh.is3p],
        ], money: true)["tripRequest"] as? [String: Any]
        guard let answer else { throw UberError.outcomeUnknown }
        let present: (String) -> Bool = { key in
            switch answer[key] {
            case nil, is NSNull: return false
            case let text as String: return !text.isEmpty
            case let flag as Bool: return flag
            default: return true
            }
        }
        if present("checkoutActionParameters") || present("plusOne") { throw UberError.outcomeUnknown }
        if present("uuid"), !present("errorCode"), !present("errorKey") { return nil }
        if !present("uuid"), let code = answer["errorCode"] as? String,
           code.range(of: "^[A-Za-z0-9_.-]{1,64}$", options: .regularExpression) != nil {
            throw UberError.refused(code)
        }
        throw UberError.outcomeUnknown
    }

    func cancel(_ trip: ActiveTrip) async throws {
        _ = try await graphql("TripCancel", ["current": true, "uuid": trip.uuid], money: true)
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
