import 'dart:async';

import 'package:flutter/services.dart';

import '../models/models.dart';

/// Bridge to the Android notification listener that reads Maps directions,
/// the active media session and call notifications. On platforms without it
/// the stream is empty and the app explains how to grant access.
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

  Stream<PhoneEvent> get events => _events
      .receiveBroadcastStream()
      .map((event) {
        if (event is Map) {
          return parseEvent(event.cast<Object?, Object?>());
        }
        return null;
      })
      .where((event) => event != null)
      .cast<PhoneEvent>();

  /// Parses one cue from the native notification listener.
  static PhoneEvent parseEvent(Map<Object?, Object?> data) {
    final type = data['type'] as String? ?? 'nav';
    final active = data['active'] as bool? ?? false;
    final title = (data['title'] as String? ?? '').trim();
    final text = (data['text'] as String? ?? '').trim();
    final subText = (data['subText'] as String? ?? '').trim();
    final postedAt = data['postedAt'] as int?;
    final kind = switch (type) {
      'media' => PhoneEventKind.media,
      'call' => PhoneEventKind.call,
      _ => PhoneEventKind.navigation,
    };
    return PhoneEvent(
      kind: kind,
      active: active,
      title: title,
      text: text,
      subText: subText,
      name: (data['name'] as String? ?? '').trim(),
      playing: data['playing'] as bool? ?? false,
      positionMs: (data['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (data['durationMs'] as num?)?.toInt() ?? 0,
      phase: (data['phase'] as String? ?? 'idle').trim(),
      postedAt: postedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(postedAt),
      preview: kind == PhoneEventKind.navigation ? parse(data) : null,
    );
  }

  /// Turns a media event into the app's playback state.
  static MediaState parseMedia(PhoneEvent event) => MediaState(
    title: event.active ? event.title : '',
    artist: event.active ? event.text : '',
    playing: event.active && event.playing,
    progress: Duration(milliseconds: event.active ? event.positionMs : 0),
    duration: Duration(milliseconds: event.active ? event.durationMs : 0),
    onScooter: event.active,
  );

  /// Turns a call event into the app's call state.
  static CallState parseCall(PhoneEvent event) {
    final phase = switch (event.phase) {
      'ringing' => CallPhase.ringing,
      'active' => CallPhase.active,
      'ended' => CallPhase.ended,
      _ => event.active ? CallPhase.ringing : CallPhase.idle,
    };
    return CallState(
      phase: phase,
      name: event.active
          ? (event.name.isNotEmpty ? event.name : event.title)
          : '',
      connectedAt: phase == CallPhase.active
          ? (event.postedAt ?? DateTime.now())
          : null,
      onScooter: event.active,
    );
  }

  /// Parses the Maps navigation payload the native listener forwards.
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
