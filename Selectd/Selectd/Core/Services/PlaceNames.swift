import CoreLocation
import Foundation
import MapKit

/// 사진을 찍은 곳의 이름. 묶음 가운데의 좌표를 100m쯤으로 뭉개 Apple 지도에 묻고, 받은 이름은 기기에 남겨 다시 묻지 않는다.
@Observable
@MainActor
final class PlaceNames {
    private static let key = "place_names.4"
    /// 도시와 동네
    private(set) var names: [String: [String]]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var asking: Set<String> = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        names = defaults.dictionary(forKey: Self.key) as? [String: [String]] ?? [:]
    }

    /// 기기 언어를 바꾸면 이름도 새로 받는다.
    private static func key(_ spot: Spot) -> String {
        String(format: "%.3f,%.3f,%@", spot.latitude, spot.longitude, Locale.current.language.minimalIdentifier)
    }

    func city(_ spot: Spot) -> String? { names[Self.key(spot)]?.first }
    func area(_ spot: Spot) -> String? { names[Self.key(spot)]?.last }

    /// 번지와 도로 이름만으로는 어디인지 떠오르지 않는다. 한국 주소는 「성동구 성수동2가」처럼 아는 이름 둘만 남긴다.
    nonisolated static func area(in address: String, language: String) -> String? {
        // isNumber는 「千代田区」의 千도 숫자로 본다.
        let isDigit: (Character) -> Bool = { $0.isASCII && $0.isNumber }
        let words = (address.split(separator: ",").first ?? "").split(separator: " ").map(String.init).filter { $0.first.map(isDigit) == false }
        if ["ja", "zh"].contains(language) { return words.last.map { String($0.prefix { !isDigit($0) }) } }
        guard language == "ko" else { return words.isEmpty ? nil : words.joined(separator: " ") }
        let known = words.filter { !$0.hasSuffix("로") && !$0.hasSuffix("길") && !$0.hasSuffix("대한민국") }
            .map { word in ["특별자치시", "특별자치도", "특별시", "광역시"].first(where: word.hasSuffix).map { String(word.dropLast($0.count)) } ?? word }
        return known.isEmpty ? nil : known.suffix(2).joined(separator: " ")
    }

    /// 이름을 받지 못하면 다음에 다시 묻는다.
    func find(_ spots: [Spot]) async {
        for spot in spots {
            let key = Self.key(spot)
            guard !Task.isCancelled else { return }
            guard names[key] == nil, asking.insert(key).inserted else { continue }
            defer { asking.remove(key) }
            let place = CLLocation(latitude: (spot.latitude * 1000).rounded() / 1000, longitude: (spot.longitude * 1000).rounded() / 1000)
            guard let request = MKReverseGeocodingRequest(location: place),
                  let item = try? await request.mapItems.first,
                  let city = item.addressRepresentations?.cityName ?? item.addressRepresentations?.regionName ?? item.name else { continue }
            let language = Locale.current.language.languageCode?.identifier ?? ""
            names[key] = [city, (item.address?.shortAddress).flatMap { Self.area(in: $0, language: language) } ?? city]
            defaults.set(names, forKey: Self.key)
        }
    }
}
