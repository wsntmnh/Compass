// ContentView.swift — main screen of the Compass （指南针） app.
// Compass dial + heading readout, then latitude/longitude, altitude,
// address, accuracy, magnetic/true north and declination.
import SwiftUI
import CoreLocation

struct ContentView: View {
    @StateObject private var loc = LocationManager()
    @StateObject private var level = LevelManager()
    @State private var toast: String?
    @State private var toastGen = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    dialSection
                    northSection
                    coordinatesSection
                    locationSection
                    accuracySection
                    if loc.needsCalibration, loc.heading != nil {
                        calibrationBanner
                    }
                    if loc.authorizationStatus == .denied || loc.authorizationStatus == .restricted {
                        permissionBanner
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .navigationTitle("指南针")
            .navigationBarTitleDisplayMode(.inline)
            .overlay(alignment: .bottom) {
                if let toast = toast {
                    Text(toast)
                        .font(.footnote)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
                        .padding(.bottom, 20)
                }
            }
            .onAppear {
                loc.requestAuthorization()
                loc.start()
                level.start()
            }
            .onDisappear {
                loc.stop()
                level.stop()
            }
        }
    }

    // MARK: - Dial (compass rose + level bubble share this one dial)

    private var dialSection: some View {
        VStack(spacing: 10) {
            CompassDial(heading: loc.displayHeading, gravity: level.gravity, isLevel: level.isLevel)
                .frame(height: 320)
            // heading readout (moved out of the dial center; the center now holds the level bubble)
            if let h = loc.displayHeading {
                HStack(spacing: 10) {
                    Text("\(Int(h.rounded()))°")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(LocationManager.shortDirectionName(for: h))
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 10) {
                    Text("—°")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                    Text("等待方向…")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }
            // level readout
            if level.isAvailable {
                Text(level.isLevel && level.isActive ? "水平 0°" : "倾斜 \(Int(level.tiltDegrees.rounded()))°")
                    .font(.subheadline)
                    .foregroundStyle(level.isLevel && level.isActive ? .green : .secondary)
                    .monospacedDigit()
            }
        }
        .padding(.top, 8)
    }

    // MARK: - North mode + heading detail

    private var northSection: some View {
        VStack(spacing: 10) {
            HStack {
                Label(loc.isTrueNorth ? "真北" : "磁北", systemImage: "safari.fill")
                    .font(.headline)
                Spacer()
                if let h = loc.heading {
                    Text("磁北 \(Int(h.magneticHeading.rounded()))°")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    if h.trueHeading >= 0 {
                        Text("真北 \(Int(h.trueHeading.rounded()))°")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            if let h = loc.displayHeading {
                HStack {
                    Text("方向")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(LocationManager.directionName(for: h))  \(Int(h.rounded()))°")
                        .font(.headline)
                        .monospacedDigit()
                }
            }
            if let dec = loc.declination {
                HStack {
                    Text("磁偏角")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(String(format: "%@%.1f°", dec >= 0 ? "+" : "−", abs(dec)))
                        .font(.subheadline)
                        .monospacedDigit()
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Coordinates

    private var coordinatesSection: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "location.fill")
                    .foregroundStyle(.indigo)
                Text("经纬度")
                    .font(.headline)
                Spacer()
                if let coord = loc.location?.coordinate {
                    Button {
                        UIPasteboard.general.string = combinedCoordinatesText(coord, altitude: loc.location?.altitude ?? 0)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showToast("经纬度、海拔已复制")
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .foregroundStyle(.indigo)
                    }
                }
            }
            if let coord = loc.location?.coordinate {
                infoRow("纬度", value: LocationManager.formatLatitude(coord.latitude))
                Divider()
                infoRow("经度", value: LocationManager.formatLongitude(coord.longitude))
                Divider()
                infoRow("海拔", value: altitudeText)
            } else {
                Text("正在定位…")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var altitudeText: String {
        guard let loc = loc.location else { return "—" }
        return String(format: "%.0f 米", loc.altitude)
    }

    // MARK: - Geographic location

    private var locationSection: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "mappin.and.ellipse")
                    .foregroundStyle(.indigo)
                Text("地理位置")
                    .font(.headline)
                Spacer()
                if !loc.address.isEmpty {
                    Button {
                        UIPasteboard.general.string = loc.address
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showToast("地理位置已复制")
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .foregroundStyle(.indigo)
                    }
                }
            }
            if loc.address.isEmpty {
                HStack {
                    Text(loc.location == nil ? "正在定位…" : "正在解析地址…")
                        .foregroundStyle(.secondary)
                    Spacer()
                    if loc.isGeocoding { ProgressView().controlSize(.small) }
                }
            } else {
                Text(loc.address)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Accuracy

    private var accuracySection: some View {
        VStack(spacing: 10) {
            sectionTitle("精度", icon: "scope")
            if let l = loc.location {
                infoRow("定位精度", value: String(format: "±%.0f 米", l.horizontalAccuracy))
                Divider()
                infoRow("海拔精度", value: String(format: "±%.0f 米", l.verticalAccuracy))
            } else {
                Text("正在定位…")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let h = loc.heading {
                Divider()
                let acc = h.headingAccuracy
                infoRow("方向精度", value: acc < 0 ? "未校准" : String(format: "±%.0f°", acc))
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Banners

    private var calibrationBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text("指南针需要校准：请拿起手机画 8 字晃动几下，直到方向精度恢复。")
                .font(.footnote)
        }
        .padding(12)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }

    private var permissionBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "location.slash.fill")
                .foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 2) {
                Text("未获得位置权限")
                    .font(.footnote)
                    .bold()
                Text("请在“设置 → 隐私与安全性 → 定位服务”中允许指南针使用位置，否则无法显示方向和经纬度。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Helpers

    private func sectionTitle(_ title: String, icon: String) -> some View {
        HStack {
            Image(systemName: icon)
                .foregroundStyle(.indigo)
            Text(title)
                .font(.headline)
            Spacer()
        }
    }

    private func infoRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .monospacedDigit()
        }
    }

    /// "北纬 32.123456°\n东经 118.123456°\n海拔 45 米" — the combined clipboard text.
    private func combinedCoordinatesText(_ coord: CLLocationCoordinate2D, altitude: Double) -> String {
        [
            LocationManager.formatLatitude(coord.latitude),
            LocationManager.formatLongitude(coord.longitude),
            String(format: "海拔 %.0f 米", altitude)
        ].joined(separator: "\n")
    }

    private func showToast(_ text: String) {
        toastGen += 1
        let gen = toastGen
        toast = text
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                if gen == toastGen { toast = nil }
            }
        }
    }
}
