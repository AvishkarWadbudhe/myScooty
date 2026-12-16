import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:myscooty/models/models.dart';

void main() {
  test('foreground service ride JSON stays compatible with Ride', () {
    // This is the shape VidaBleForegroundService writes to `flutter.rides`.
    const raw = '''
    {
      "id": "ride-1000",
      "start": 1000,
      "end": 46000,
      "distanceM": 60000.0,
      "durationS": 45,
      "peakKmh": 52.0,
      "avgKmh": 48.0,
      "socStart": 90.0,
      "socEnd": 82.0,
      "startPlace": "Home",
      "endPlace": "Parked",
      "track": [[12.97, 77.61], [12.98, 77.62]],
      "speeds": [40.0, 52.0],
      "mode": null
    }
    ''';

    final ride = Ride.fromJson(
      (jsonDecode(raw) as Map).cast<String, Object?>(),
    );

    expect(ride.id, 'ride-1000');
    expect(ride.distanceM, 60000);
    expect(ride.track, hasLength(2));
    expect(ride.startPlace, 'Home');
    expect(ride.endPlace, 'Parked');
  });

  test('foreground service parked spot JSON stays compatible with ParkedSpot', () {
    // This is the shape VidaBleForegroundService writes to
    // `flutter.parked_spot`.
    const raw = '''
    {
      "lat": 12.9716,
      "lng": 77.5946,
      "accuracyM": 8.0,
      "time": 46000,
      "place": "Parked"
    }
    ''';

    final spot = ParkedSpot.fromJson(
      (jsonDecode(raw) as Map).cast<String, Object?>(),
    );

    expect(spot.lat, 12.9716);
    expect(spot.lng, 77.5946);
    expect(spot.accuracyM, 8);
    expect(spot.time.millisecondsSinceEpoch, 46000);
    expect(spot.place, 'Parked');
  });
}
