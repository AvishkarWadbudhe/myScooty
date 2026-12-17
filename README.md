# MyScooty

A warm, glanceable companion for Hero Vida scooters, built with Flutter.

MyScooty puts the scooter's range, battery and live link in one calm dashboard,
mirrors Google Maps directions to the cluster, and keeps a private history of
rides, charging and pack health. It is an independent project and is **not
affiliated with, endorsed by or connected to Hero MotoCorp or Vida**.

## What it does

- **Live scooter data** over Bluetooth LE: total/front/rear state of charge,
  pack health and temperature, vehicle state, odometer and speed limit.
- **Range estimate** calibrated to the scooter's displayed full charge: 99 km
  Eco, 70 km Ride and 60 km Sport, then learned from your own rides (EWMA,
  normalised per mode).
- **Ride recording** from the phone's GPS while the scooter is connected: the
  app asks for location on open, records when it detects movement, and stores
  distance, duration, average/peak speed and a route trace locally.
- **Parked spot**: when a ride stops, the last GPS fix becomes the parked location
  shown on Home as an OpenStreetMap preview, with one-tap walking directions.
- **Activity notifications**: connection, background BLE service, ride start,
  ride saved, parked location and disconnection alerts.
- **Backup and restore**: More → Data & about exports ride, charging, parking and
  settings history as a JSON file and imports it again. Bluetooth PINs are never
  included in a backup.
- **Driving directions**: reads Google Maps' navigation notification on Android
  and mirrors the next turn to the scooter display.
- **Charging insights**: charge rate, sessions, battery health trend and pack
  balance.
- **Private by default**: all data stays on the phone; nothing is uploaded.

## Interface

MyScooty uses its own electric-EV design language rather than a stock Material
look:

- A light-first porcelain-and-electric theme with a matched deep navy theme for
  night riding, both using flat, static surface colours.
- A bold range-first hero card with separate front and rear battery dials on a
  flat accent surface.
- A floating navigation capsule with a solid accent selected pill.
- Flat-coloured cards, metric tiles, grouped lists, segmented controls and
  connection chips that adapt to light and dark mode.
- Five accent palettes (Mint — the default light green, Ember, Ocean, Violet
  and Aurora), each with coordinated light and dark surface colours and one
  static accent colour.
- Light, dark or system brightness and accent colour can be changed any time
  under More → Appearance.
- A custom MyScooty mark on every primary screen and in the launcher icon.

## Requirements

- Flutter 3.50+ / Dart 3.14+
- Android 7.0+ with Bluetooth LE for a real scooter link
- Google Maps installed for turn-by-turn mirroring
- Optional: notification access, location and Bluetooth permissions

## Run it

```bash
flutter pub get
flutter run
```

Build a debug APK:

```bash
flutter build apk --debug
```

## Tests

```bash
flutter analyze
flutter test
```

The tests cover ride/range maths, the Vida BMS and vehicle-state decoders, the
Google Maps notification parser, backup round-trips, and a widget smoke test
that walks the onboarding flow and every tab.

## Scooter link

MyScooty reads the plaintext telemetry services on the Vida TCU. It deliberately
does **not** use the encrypted command interface, so it cannot unlock, start or
change settings on the scooter. Protocol notes live in [`docs/hero-vida.md`](docs/hero-vida.md).

## Project layout

- `lib/state/app_state.dart` — single `ChangeNotifier` that owns real telemetry,
  rides, navigation, media/call state and persistence.
- `lib/services/` — BLE link, Vida protocol, GPS ride tracker, navigation bridge
  and local storage.
- `lib/screens/` — onboarding, home, navigate, rides, insights, more, pairing.
- `lib/widgets/` — range hero, charts, shared cards and banners.
- `lib/logic/ride_math.dart` — pure ride, range and navigation helpers.
- `android/app/src/main/kotlin/.../MapsNavListener.kt` — opt-in notification
  listener for Google Maps.
