import 'package:flutter_test/flutter_test.dart';
import 'package:myscooty/logic/ble_address.dart';

void main() {
  test('normalises MAC addresses', () {
    expect(normalizeBluetoothAddress('00:80:E1:2A:26:B3'), '00:80:E1:2A:26:B3');
    expect(normalizeBluetoothAddress('00-80-e1-2a-26-b3'), '00:80:E1:2A:26:B3');
    expect(normalizeBluetoothAddress('0080e12a26b3'), '00:80:E1:2A:26:B3');
    expect(
      normalizeBluetoothAddress('  00 80 e1 2a 26 b3  '),
      '00:80:E1:2A:26:B3',
    );
  });

  test('keeps Apple-style identifiers', () {
    const id = 'E621E1F8-C36C-495A-93FC-0C247A3E6E5F';
    expect(normalizeBluetoothAddress(id.toLowerCase()), id);
  });

  test('rejects empty and malformed input', () {
    expect(normalizeBluetoothAddress(''), isNull);
    expect(normalizeBluetoothAddress('not-an-address'), isNull);
    expect(normalizeBluetoothAddress('00:80:E1:2A:26'), isNull);
  });
}
