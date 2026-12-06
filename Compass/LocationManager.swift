// LocationManager.swift — CoreLocation wrapper for the Compass （指南针） app.
// Provides heading (magnetic + true north), location (lat/long/altitude),
// accuracy, and reverse-geocoded address. All updates are published for SwiftUI.
import Foundation
import CoreLocation
import Combine

@MainActor
final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var lastGeocodeLocation: CLLocation?
    private var lastGeocodeTime = Date.distantPast

    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var heading: CLHeading?
    @Published var location: CLLocation?
    @Published var address: String = ""
    @Published var isGeocoding = false

    /// Preferred heading: true north when available, else magnetic north.
    var displayHeading: CLLocationDirection? {
        guard let h = heading else { return nil }
        if h.trueHeading >= 0 { return h.trueHeading }
        return h.magneticHeading
    }

    /// True if the displayed heading is true north (vs magnetic north).
    var isTrueNorth: Bool {
        guard let h = heading else { return false }
        return h.trueHeading >= 0
    }

    /// Magnetic declination (true - magnetic), degrees. Nil when true heading is unavailable.
    var declination: CLLocationDirection? {
        guard let h = heading, h.trueHeading >= 0 else { return nil }
        var d = h.trueHeading - h.magneticHeading
        if d > 180 { d -= 360 }
        if d < -180 { d += 360 }
        return d
    }

    /// Heading accuracy: < 0 means uncalibrated / invalid.
    var headingAccuracy: CLLocationDirection {
        heading?.headingAccuracy ?? -1
    }

    /// Compass needs calibration when accuracy is invalid or worse than 30°.
    var needsCalibration: Bool {
        headingAccuracy < 0 || headingAccuracy > 30
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.headingFilter = 1 // degrees; smooth live updates
        manager.distanceFilter = kCLDistanceFilterNone
        authorizationStatus = manager.authorizationStatus
    }

    func requestAuthorization() {
        manager.requestWhenInUseAuthorization()
    }

    func start() {
        guard authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways else { return }
        manager.startUpdatingHeading()
        manager.startUpdatingLocation()
    }

    func stop() {
        manager.stopUpdatingHeading()
        manager.stopUpdatingLocation()
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        Task { @MainActor in
            self.heading = newHeading
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            self.location = latest
            self.maybeGeocode(latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Keep the last known values; the UI shows the stale state.
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.authorizationStatus = manager.authorizationStatus
            if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
                self.start()
            } else {
                self.stop()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        Task { @MainActor in
            self.authorizationStatus = status
        }
    }

    // MARK: - Reverse geocoding (throttled: ≥ 50 m moved or ≥ 10 s elapsed)

    private func maybeGeocode(_ loc: CLLocation) {
        if let last = lastGeocodeLocation,
           loc.distance(from: last) < 50,
           Date().timeIntervalSince(lastGeocodeTime) < 10 {
            return
        }
        lastGeocodeLocation = loc
        lastGeocodeTime = Date()
        isGeocoding = true
        geocoder.reverseGeocodeLocation(loc) { [weak self] placemarks, _ in
            guard let self else { return }
            Task { @MainActor in
                self.isGeocoding = false
                guard let p = placemarks?.first else { return }
                self.address = Self.formatAddress(p)
            }
        }
    }

    /// "江苏省南京市江宁区秣陵街道" style address from a placemark.
    static func formatAddress(_ p: CLPlacemark) -> String {
        var parts: [String] = []
        if let v = p.administrativeArea, !v.isEmpty { parts.append(v) }
        if let v = p.locality, !v.isEmpty, v != p.administrativeArea { parts.append(v) }
        if let v = p.subLocality, !v.isEmpty { parts.append(v) }
        if let v = p.thoroughfare, !v.isEmpty { parts.append(v) }
        if let v = p.subThoroughfare, !v.isEmpty { parts.append(v) }
        if parts.isEmpty {
            if let v = p.name, !v.isEmpty { return v }
            return "未知位置"
        }
        return parts.joined()
    }

    // MARK: - Formatting helpers

    /// 0-360° -> 16-wind Chinese direction （北 / 北东北 / 东北 …).
    static func directionName(for degrees: CLLocationDirection) -> String {
        let names = ["北", "北东北", "东北", "东北东", "东", "东南东", "东南", "东南南",
                     "南", "南西南", "西南", "西南西", "西", "西北西", "西北", "西北北"]
        var d = degrees.truncatingRemainder(dividingBy: 360)
        if d < 0 { d += 360 }
        let idx = Int((d + 11.25) / 22.5) % 16
        return names[idx]
    }

    /// 8-wind short direction （北 / 东北 / 东 / 东南 / 南 / 西南 / 西 / 西北）.
    static func shortDirectionName(for degrees: CLLocationDirection) -> String {
        let names = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        var d = degrees.truncatingRemainder(dividingBy: 360)
        if d < 0 { d += 360 }
        let idx = Int((d + 22.5) / 45) % 8
        return names[idx]
    }

    /// Latitude -> "北纬 32.123456°" / "南纬 …".
    static func formatLatitude(_ lat: CLLocationDegrees) -> String {
        let hemi = lat >= 0 ? "北纬" : "南纬"
        return String(format: "%@ %.6f°", hemi, abs(lat))
    }

    /// Longitude -> "东经 118.123456°" / "西经 …".
    static func formatLongitude(_ lon: CLLocationDegrees) -> String {
        let hemi = lon >= 0 ? "东经" : "西经"
        return String(format: "%@ %.6f°", hemi, abs(lon))
    }
}
