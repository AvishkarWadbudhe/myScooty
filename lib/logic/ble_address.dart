/// Normalises a Bluetooth address typed in by hand.
///
/// Android uses `AA:BB:CC:DD:EE:FF`; this accepts that form, dash or space
/// separators and plain hex. Apple device identifiers (UUIDs) are returned
/// uppercased unchanged, because they are valid remote ids there. Returns null
/// when the input is neither.
String? normalizeBluetoothAddress(String input) {
  final raw = input.trim().toUpperCase();
  if (raw.isEmpty) return null;
  final hex = raw.replaceAll(RegExp(r'[^0-9A-F]'), '');
  if (hex.length == 12) {
    final parts = <String>[];
    for (var i = 0; i < 12; i += 2) {
      parts.add(hex.substring(i, i + 2));
    }
    return parts.join(':');
  }
  final uuid = RegExp(
    r'^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$',
  );
  return uuid.hasMatch(raw) ? raw : null;
}
