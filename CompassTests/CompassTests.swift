// CompassTests.swift — unit tests for the Compass （指南针） app.
// Only pure formatting helpers are tested here; live heading/location
// needs a real device with GPS + magnetometer.
import XCTest
@testable import Compass

final class CompassTests: XCTestCase {
    func testShortDirectionName() {
        XCTAssertEqual(LocationManager.shortDirectionName(for: 0), "北")
        XCTAssertEqual(LocationManager.shortDirectionName(for: 45), "东北")
        XCTAssertEqual(LocationManager.shortDirectionName(for: 90), "东")
        XCTAssertEqual(LocationManager.shortDirectionName(for: 135), "东南")
        XCTAssertEqual(LocationManager.shortDirectionName(for: 180), "南")
        XCTAssertEqual(LocationManager.shortDirectionName(for: 225), "西南")
        XCTAssertEqual(LocationManager.shortDirectionName(for: 270), "西")
        XCTAssertEqual(LocationManager.shortDirectionName(for: 315), "西北")
        XCTAssertEqual(LocationManager.shortDirectionName(for: 360), "北")
        XCTAssertEqual(LocationManager.shortDirectionName(for: 22), "北")
        XCTAssertEqual(LocationManager.shortDirectionName(for: 23), "东北")
    }

    func testDirectionName16Wind() {
        XCTAssertEqual(LocationManager.directionName(for: 0), "北")
        XCTAssertEqual(LocationManager.directionName(for: 22.5), "北东北")
        XCTAssertEqual(LocationManager.directionName(for: 45), "东北")
        XCTAssertEqual(LocationManager.directionName(for: 90), "东")
        XCTAssertEqual(LocationManager.directionName(for: 180), "南")
        XCTAssertEqual(LocationManager.directionName(for: 270), "西")
        XCTAssertEqual(LocationManager.directionName(for: 359), "北")
    }

    func testRoundedHeadingDegrees() {
        XCTAssertEqual(LocationManager.roundedHeadingDegrees(0), 0)
        XCTAssertEqual(LocationManager.roundedHeadingDegrees(359.6), 0) // never 360
        XCTAssertEqual(LocationManager.roundedHeadingDegrees(359.4), 359)
        XCTAssertEqual(LocationManager.roundedHeadingDegrees(360), 0)
        XCTAssertEqual(LocationManager.roundedHeadingDegrees(90.5), 91)
        XCTAssertEqual(LocationManager.roundedHeadingDegrees(-1), 359)
    }

    func testFormatAccuracy() {
        XCTAssertEqual(LocationManager.formatAccuracy(5), "±5 米")
        XCTAssertEqual(LocationManager.formatAccuracy(0), "±0 米")
        XCTAssertEqual(LocationManager.formatAccuracy(-1), "未知") // negative = invalid
    }

    func testFormatLatitude() {
        XCTAssertEqual(LocationManager.formatLatitude(32.123456), "北纬 32.123456°")
        XCTAssertEqual(LocationManager.formatLatitude(-32.5), "南纬 32.500000°")
        XCTAssertEqual(LocationManager.formatLatitude(0), "北纬 0.000000°")
    }

    func testFormatLongitude() {
        XCTAssertEqual(LocationManager.formatLongitude(118.123456), "东经 118.123456°")
        XCTAssertEqual(LocationManager.formatLongitude(-118.25), "西经 118.250000°")
        XCTAssertEqual(LocationManager.formatLongitude(0), "东经 0.000000°")
    }
}
