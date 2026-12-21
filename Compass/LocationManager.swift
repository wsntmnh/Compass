// LocationManager.swift — CoreLocation wrapper for the Compass （指南针） app.
// Provides heading (magnetic + true north), location (lat/long/altitude),
// accuracy, and reverse-geocoded address. All updates are published for SwiftUI.
import Foundation
import CoreLocation
import Combine
#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var lastGeocodeLocation: CLLocation?
    private var lastGeocodeTime = Date.distantPast
    private var lastSuccessfulGeocodeLocation: CLLocation?
    private var lastPublishedHeadingValue: CLLocationDirection?

    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var heading: CLHeading?
    @Published var location: CLLocation?
    @Published var address: String = ""
    @Published var isGeocoding = false
    /// Last reverse-geocode attempt failed; any shown address may be stale.
    @Published var geocodeFailed = false
    /// User-facing location failure (nil when location is working).
    @Published var locationErrorMessage: String?
    /// User-facing heading failure (nil when heading is working).
    @Published var headingErrorMessage: String?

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
        updateHeadingOrientation()
    }

    func requestAuthorization() {
        manager.requestWhenInUseAuthorization()
    }

    func start() {
        guard authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways else { return }
        updateHeadingOrientation()
        manager.startUpdatingHeading()
        manager.startUpdatingLocation()
    }

    func stop() {
        manager.stopUpdatingHeading()
        manager.stopUpdatingLocation()
        if geocoder.isGeocoding { geocoder.cancelGeocode() }
        isGeocoding = false
    }

    // MARK: - Heading orientation (landscape / iPad)

    /// Point heading at the top of the current interface. Without this,
    /// heading stays referenced to portrait and is ~90° off in landscape.
    /// UIInterfaceOrientation is the opposite of the device orientation for
    /// landscape (interface landscapeLeft == device landscapeRight), and
    /// CLLocationManager.headingOrientation takes a CLDeviceOrientation.
    func updateHeadingOrientation(interfaceOrientation: UIInterfaceOrientation? = nil) {
        let orientation = interfaceOrientation ?? Self.currentInterfaceOrientation()
        guard let orientation else { return }
        let deviceOrientation: CLDeviceOrientation
        switch orientation {
        case .portrait:
            deviceOrientation = .portrait
        case .portraitUpsideDown:
            deviceOrientation = .portraitUpsideDown
        case .landscapeLeft:
            deviceOrientation = .landscapeRight
        case .landscapeRight:
            deviceOrientation = .landscapeLeft
        default:
            return // .unknown: keep the previous heading orientation
        }
        if manager.headingOrientation != deviceOrientation {
            manager.headingOrientation = deviceOrientation
            // Force the next heading through the redraw throttle so the dial
            // corrects immediately after rotation instead of waiting for a
            // >0.3° change from the (now differently referenced) value.
            lastPublishedHeadingValue = nil
        }
    }

    static func currentInterfaceOrientation() -> UIInterfaceOrientation? {
        #if canImport(UIKit)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        // Prefer the foreground-active scene (the visible window on iPad
        // multitasking); fall back to any scene with a known orientation.
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let orientation = scene?.interfaceOrientation, orientation != .unknown else { return nil }
        return orientation
        #else
        return nil
        #endif
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        Task { @MainActor in
            self.headingErrorMessage = nil
            // Redraw throttle: republish only on a meaningful change, or when
            // calibration state flips (accuracy sign / >30° boundary).
            let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
            if let last = self.lastPublishedHeadingValue, let current = self.heading {
                var delta = abs(value - last)
                if delta > 180 { delta = 360 - delta }
                let calibrationFlipped = (current.headingAccuracy < 0) != (newHeading.headingAccuracy < 0)
                    || (current.headingAccuracy > 30) != (newHeading.headingAccuracy > 30)
                let trueNorthFlipped = (current.trueHeading >= 0) != (newHeading.trueHeading >= 0)
                if delta < 0.3, !calibrationFlipped, !trueNorthFlipped {
                    return
                }
            }
            self.lastPublishedHeadingValue = value
            self.heading = newHeading
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            self.locationErrorMessage = nil
            // Redraw throttle: while stationary, GPS jitter would otherwise
            // republish (and redraw) constantly. Publish on real movement,
            // a material accuracy/altitude change, or if we have nothing yet.
            if let current = self.location {
                let moved = latest.distance(from: current)
                let accuracyChanged = abs(latest.horizontalAccuracy - current.horizontalAccuracy) >= 2
                    || (latest.horizontalAccuracy < 0) != (current.horizontalAccuracy < 0)
                    || (latest.verticalAccuracy < 0) != (current.verticalAccuracy < 0)
                let altitudeChanged = abs(latest.altitude - current.altitude) >= 3
                if moved < 1, !accuracyChanged, !altitudeChanged {
                    return
                }
            }
            self.location = latest
            self.maybeGeocode(latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            guard let clError = error as? CLError else {
                if self.location == nil {
                    self.locationErrorMessage = "定位失败，请检查定位服务后重试。"
                }
                return
            }
            switch clError.code {
            case .denied:
                self.locationErrorMessage = "定位被拒绝，请在“设置 → 隐私与安全性 → 定位服务”中允许指南针使用位置。"
            case .headingFailure:
                self.headingErrorMessage = "方向传感器暂时不可用，请远离磁性物体后重试。"
            case .locationUnknown:
                // Transient: only surface it when we have no fix at all, or
                // the last fix is stale; a brief unknown with a recent fix
                // is normal and should not flash an error.
                if self.location == nil {
                    self.locationErrorMessage = "暂时无法定位，请到开阔处或检查定位服务。"
                } else if let fix = self.location, Date().timeIntervalSince(fix.timestamp) > 60 {
                    self.locationErrorMessage = "定位信号弱，当前位置可能已过期，请到开阔处重试。"
                }
            default:
                if self.location == nil {
                    self.locationErrorMessage = "定位失败，请检查定位服务后重试。"
                }
            }
        }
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

    // MARK: - Reverse geocoding
    //
    // Throttle: geocode on real movement (≥ 50 m from the last attempt).
    // While stationary with a good address, never re-geocode just because
    // time passed (the old ≥50 m OR ≥10 s rule re-geocoded every 10 s
    // forever). Only retry a failed/empty lookup, at most every 30 s.

    private func maybeGeocode(_ loc: CLLocation) {
        if geocoder.isGeocoding { return }
        let now = Date()
        if let last = lastGeocodeLocation {
            let moved = loc.distance(from: last)
            let elapsed = now.timeIntervalSince(lastGeocodeTime)
            if moved < 50 {
                if !address.isEmpty, !geocodeFailed { return } // stationary, address still valid
                if elapsed < 30 { return } // failed/empty: retry at most every 30 s
            } else if elapsed < 5, moved < 500 {
                return // moving fast: don't hammer the geocoder
            }
        }
        lastGeocodeLocation = loc
        lastGeocodeTime = now
        isGeocoding = true
        geocoder.reverseGeocodeLocation(loc) { [weak self] placemarks, error in
            guard let self else { return }
            Task { @MainActor in
                self.isGeocoding = false
                if error != nil || placemarks?.first == nil {
                    // Failure: flag it so the UI annotates/clears instead of
                    // silently presenting an old address as current. If we
                    // have moved well away from where the shown address was
                    // resolved, drop it rather than mislead.
                    self.geocodeFailed = true
                    // Moved well away from where the shown address was
                    // resolved: drop it instead of presenting it as current.
                    // Near that spot, keep it and let the UI annotate it stale.
                    if let resolved = self.lastSuccessfulGeocodeLocation,
                       loc.distance(from: resolved) >= 50 {
                        self.address = ""
                    }
                    return
                }
                if let p = placemarks?.first {
                    self.geocodeFailed = false
                    self.lastSuccessfulGeocodeLocation = loc
                    self.address = Self.formatAddress(p)
                }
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

    /// Heading rounded for display, always 0...359 (359.6° shows 0°, not 360°).
    static func roundedHeadingDegrees(_ degrees: CLLocationDirection) -> Int {
        var d = degrees.truncatingRemainder(dividingBy: 360)
        if d < 0 { d += 360 }
        return Int(d.rounded()) % 360
    }

    /// Accuracy for display; negative accuracy means invalid, never "±-1 米".
    static func formatAccuracy(_ accuracy: CLLocationAccuracy, unit: String = "米") -> String {
        guard accuracy >= 0 else { return "未知" }
        return String(format: "±%.0f %@", accuracy, unit)
    }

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
