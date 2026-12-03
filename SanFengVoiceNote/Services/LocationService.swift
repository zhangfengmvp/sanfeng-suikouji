import Foundation
import CoreLocation

/// 定位解析城市/区县。失败绝不阻塞记账，静默降级为默认城市。
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationService()

    private let manager = CLLocationManager()
    private var geocoder = CLGeocoder()
    private var completion: ((String?) -> Void)?

    @Published var currentCity: String?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func requestIfNeeded() {
        let status = manager.authorizationStatus
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    /// 尝试解析当前城市；超时 6 秒返回 nil
    func resolveCity(completion: @escaping (String?) -> Void) {
        let status = manager.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways else {
            completion(nil)
            return
        }
        self.completion = completion
        manager.requestLocation()

        DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) { [weak self] in
            guard let self = self, self.completion != nil else { return }
            let c = self.completion
            self.completion = nil
            c?(self.currentCity)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { finish(nil); return }
        geocoder.reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "zh_CN")) { [weak self] placemarks, _ in
            guard let self = self else { return }
            let pm = placemarks?.first
            let name = pm?.subAdministrativeArea ?? pm?.locality
            self.currentCity = name
            self.finish(name)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(nil)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        if status == .authorizedWhenInUse || status == .authorizedAlways {
            manager.requestLocation()
        }
    }

    private func finish(_ city: String?) {
        let c = completion
        completion = nil
        c?(city)
    }
}
