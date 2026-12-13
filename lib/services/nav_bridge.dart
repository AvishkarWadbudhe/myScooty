import 'dart:async';

import 'package:flutter/services.dart';

import '../models/models.dart';

/// Bridge to the Android notification listener that reads Google Maps'
/// navigation notification. On platforms without it the stream is empty and
/// the Navigate tab explains how to set it up.
class NavBridge {
  NavBridge();

  static const MethodChannel _method = MethodChannel('myscooty/navigation');
  static const EventChannel _events = EventChannel(
    'myscooty/navigation/events',
  );

  bool _listenerConnected = false;
  bool get listenerConnected => _listenerConnected;

  Future<bool> hasNotificationAccess() async {
    try {
      final result =
          await _method.invokeMethod<bool>('hasNotificationAccess') ?? false;
      _listenerConnected = result;
      return result;
    } catch (_) {
      return false;
    }
  }

  Future<void> openNotificationAccessSettings() async {
    try {
      await _method.invokeMethod<void>('openNotificationAccessSettings');
    } catch (_) {}
  }

  Stream<NavPreview> get previews => _events
      .receiveBroadcastStream()
      .map((event) {
        if (event is Map) {
          return parse(event.cast<Object?, Object?>());
        }
        return null;
      })
      .where((event) => event != null)
      .cast<NavPreview>();

  /// Parses the notification payload the native listener forwards.
  static NavPreview parse(Map<Object?, Object?> data) {
    final title = (data['title'] as String? ?? '').trim();
    final text = (data['text'] as String? ?? '').trim();
    final subText = (data['subText'] as String? ?? '').trim();
    final active = data['active'] as bool? ?? false;
    if (!active) return const NavPreview(active: false);

    final maneuver = Maneuver.fromGoogleTitle(title);
    final distance =
        _parseDistance(text) ??
        _parseDistance(title) ??
        _parseDistance(subText);
    final remaining = _parseRemainingMeters(subText);
    final minutes = _parseMinutes(subText) ?? _parseMinutes(text);
    final road = _parseRoad(title);
    final now = DateTime.now();

    return NavPreview(
      active: true,
      maneuver: maneuver,
      distanceM: distance,
      road: road,
      remainingM: remaining,
      remainingMin: minutes,
      arrival: minutes == null ? null : now.add(Duration(minutes: minutes)),
      onScooter: true,
      instruction: title,
      updatedAt: now,
    );
  }

  static double? _parseDistance(String text) {
    if (text.isEmpty) return null;
    final match = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*(km|m)\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (match == null) return null;
    final value = double.tryParse(match.group(1)!.replaceAll(',', '.'));
    if (value == null) return null;
    return match.group(2)!.toLowerCase() == 'km' ? value * 1000 : value;
  }

  static double? _parseRemainingMeters(String subText) {
    if (subText.isEmpty) return null;
    final match = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*(km|m)\b',
      caseSensitive: false,
    ).allMatches(subText).toList();
    if (match.isEmpty) return null;
    final last = match.last;
    final value = double.tryParse(last.group(1)!.replaceAll(',', '.'));
    if (value == null) return null;
    return last.group(2)!.toLowerCase() == 'km' ? value * 1000 : value;
  }

  static int? _parseMinutes(String text) {
    if (text.isEmpty) return null;
    final match = RegExp(r'(\d+)\s*min', caseSensitive: false).firstMatch(text);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  static String? _parseRoad(String title) {
    if (title.isEmpty) return null;
    var road = title;
    final onto = RegExp(
      r'\b(?:onto|toward|towards|via)\s+(.+)$',
      caseSensitive: false,
    );
    final match = onto.firstMatch(title);
    if (match != null) {
      road = match.group(1)!;
    } else {
      // "Turn left", "Head north", "Continue straight" — no road named.
      if (RegExp(
        r'^(turn|head|continue|keep|merge|take|enter|exit|arrive|drive)',
        caseSensitive: false,
      ).hasMatch(title)) {
        return null;
      }
    }
    road = road.split(RegExp(r'[,(]')).first.trim();
    if (road.isEmpty) return null;
    return road;
  }
}
