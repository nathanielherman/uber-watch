import CoreLocation
import Foundation

struct Place: Codable, Hashable, Identifiable {
    var title: String
    var subtitle: String
    var latitude: Double
    var longitude: Double

    var id: String { "\(title)|\(latitude)|\(longitude)" }
    var address: String { subtitle.isEmpty ? title : "\(title), \(subtitle)" }
}

enum UberLink {
    /// Uber's rider web app reads pickup and drop-off as JSON query values on this route.
    static func trip(pickup: Place?, dropoff: Place) -> URL {
        var items: [URLQueryItem] = []
        if let pickup { items.append(URLQueryItem(name: "pickup", value: json(pickup))) }
        items.append(URLQueryItem(name: "drop[0]", value: json(dropoff)))
        var components = URLComponents(string: "https://m.uber.com/go/product-selection")!
        components.queryItems = items
        return components.url!
    }

    private static func json(_ place: Place) -> String {
        var fields: [String: Any] = ["latitude": place.latitude, "longitude": place.longitude]
        if !place.title.isEmpty { fields["addressLine1"] = place.title }
        if !place.subtitle.isEmpty { fields["addressLine2"] = place.subtitle }
        let data = try! JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }
}

enum RecentPlaces {
    private static let key = "recentPlaces"

    static func load() -> [Place] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Place].self, from: data)) ?? []
    }

    static func add(_ place: Place) {
        var places = load().filter { $0.id != place.id }
        places.insert(place, at: 0)
        if let data = try? JSONEncoder().encode(Array(places.prefix(8))) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
