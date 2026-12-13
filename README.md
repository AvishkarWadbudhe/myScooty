# MyScooty

A warm, glanceable companion for Hero Vida scooters, built with Flutter.

MyScooty puts the scooter's range, battery and live link in one calm dashboard,
mirrors Google Maps directions to the cluster, and keeps a private history of
rides, charging and pack health. It is an independent project and is **not
affiliated with, endorsed by or connected to Hero MotoCorp or Vida**.

## What it does

- **Live scooter data** over Bluetooth LE: total/front/rear state of charge,
  pack health and temperature, vehicle state, odometer and speed limit.
- **Range estimate** that starts at a conservative 1.12 km/% and learns from
  your own rides (EWMA, clamped to 0.70–1.60 km/%).
- **Ride recording** from the phone's GPS while the app is in the foreground,
  with distance, duration, average/peak speed and a speed trace.
- **Driving directions**: reads Google Maps' navigation notification on Android
  and mirrors the next turn to the scooter display.
- **Charging insights**: charge rate, sessions, battery health trend and pack
  balance.
- **Private by default**: all data stays on the phone; nothing is uploaded.

## Interface

MyScooty uses its own warm tangerine-and-paper design language rather than a
stock Material look:

- A light-first theme with a matched deep theme for night riding.
- A bold range-first hero card with a battery silhouette and brand gradient.
- A floating capsule navigation bar.
- Editorial section labels, soft cards and compact metric tiles.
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
Google Maps notification parser, and a widget smoke test that walks the
onboarding flow and every tab.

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
