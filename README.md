# 指南针 Compass — iOS compass app

Native SwiftUI compass app using CoreLocation.

## Features

- **Compass dial**: rotating rose (Canvas), degree ticks, cardinal labels, fixed north marker, live heading readout.
- **Heading**: true north when available, magnetic north fallback; both values shown, plus magnetic declination.
- **Coordinates**: latitude / longitude (6 decimals, with hemisphere), altitude.
- **Geographic location**: reverse-geocoded address (province / city / district / street).
- **Accuracy**: horizontal / vertical / heading accuracy.
- **Calibration**: banner prompting a figure-8 motion when heading accuracy is poor or invalid.
- **Permission**: explains how to enable location access when denied.

No network requests of its own (reverse geocoding uses Apple's CLGeocoder). No analytics.

## Build

GitHub Actions (`.github/workflows/build-ipa.yml`) builds an unsigned IPA on a macOS runner:

```bash
python3 compass_api.py build-ipa --public   # via the registered custom.github credential
```

Install the unsigned IPA with Sideloadly / AltStore self-signing.

## Version

1.1.0 (build 10) 正式版. Bundle ID `com.shidongliang.compass`, display name 指南针.
