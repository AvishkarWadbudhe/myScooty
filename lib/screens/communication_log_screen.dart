import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Live view of every GATT frame exchanged with the scooter, plus the app
/// events around it. Actions at the top generate traffic on demand so a bug
/// can be reproduced while the log is capturing.
class CommunicationLogScreen extends StatefulWidget {
  const CommunicationLogScreen({super.key});

  @override
  State<CommunicationLogScreen> createState() => _CommunicationLogScreenState();
}

class _CommunicationLogScreenState extends State<CommunicationLogScreen> {
  /// 0 = all, 1 = sent, 2 = received, 3 = events.
  int _filter = 0;
  bool _sharing = false;

  static const _maxShown = 250;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final frames = state.frames;
    final filtered = switch (_filter) {
      1 => frames.where((f) => f.direction == BleFrameDirection.tx).toList(),
      2 => frames.where((f) => f.direction == BleFrameDirection.rx).toList(),
      3 => frames.where((f) => f.direction == BleFrameDirection.event).toList(),
      _ => frames,
    };
    final visible = filtered.length > _maxShown
        ? filtered.sublist(filtered.length - _maxShown)
        : filtered;

    return AppScreen(
      title: 'Communication log',
      subtitle:
          '${frames.length} entries · '
          '${state.captureFrames ? 'capturing' : 'paused'}',
      leading: const BackButton(),
      trailing: [
        IconButton(
          icon: _sharing
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.ios_share),
          tooltip: 'Share log',
          onPressed: frames.isEmpty || _sharing
              ? null
              : () => _shareLog(context, state),
        ),
      ],
      children: [
        _statusCard(context, state),
        const Gap(AppSpacing.gap),
        _statsCard(context, state),
        const Gap(AppSpacing.section),
        SectionHeader('Capture'),
        ListGroup(
          children: [
            SwitchRow(
              title: 'Record traffic',
              supporting: 'Every GATT read, write and notification',
              icon: Icons.fiber_manual_record,
              value: state.captureFrames,
              onChanged: state.setFrameCapture,
            ),
            ListRow(
              title: 'Clear log',
              supporting: '${frames.length} entries on this phone',
              icon: Icons.delete_outline,
              onTap: frames.isEmpty
                  ? null
                  : () => _confirmClear(context, state),
            ),
          ],
        ),
        const Gap(AppSpacing.section),
        SectionHeader(
          'Link actions',
          trailing: Text(
            state.connected ? 'Connected' : 'Offline',
            style: context.text.labelMedium!.copyWith(
              color: state.connected
                  ? context.colors.primary
                  : context.colors.onSurfaceVariant,
            ),
          ),
        ),
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: state.collectDiagnostics,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: const Text('Collect logs'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _action(
                    context,
                    icon: state.connected ? Icons.link_off : Icons.bluetooth,
                    label: state.connected ? 'Disconnect' : 'Connect',
                    enabled: state.connected || state.activeScooter != null,
                    onPressed: () => state.connected
                        ? state.disconnect()
                        : state.connectActive(),
                  ),
                  _action(
                    context,
                    icon: Icons.radar,
                    label: 'Scan',
                    onPressed: () => state.scan(),
                  ),
                  _action(
                    context,
                    icon: Icons.memory,
                    label: 'Read TCU info',
                    enabled: state.connected,
                    onPressed: state.readTcuInfo,
                  ),
                  _action(
                    context,
                    icon: Icons.battery_std,
                    label: 'Request stats',
                    enabled: state.connected,
                    onPressed: state.requestStats,
                  ),
                  _action(
                    context,
                    icon: Icons.monitor_heart,
                    label: 'Heartbeat',
                    enabled: state.connected,
                    onPressed: state.sendHeartbeat,
                  ),
                ],
              ),
            ],
          ),
        ),
        const Gap(AppSpacing.gap),
        SectionHeader('Test the cluster'),
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _action(
                    context,
                    icon: Icons.call,
                    label: 'Test call',
                    enabled: state.connected,
                    onPressed: state.sendTestCall,
                  ),
                  _action(
                    context,
                    icon: Icons.turn_right,
                    label: 'Test turn',
                    enabled: state.connected,
                    onPressed: state.sendTestNavigation,
                  ),
                  _action(
                    context,
                    icon: Icons.music_note,
                    label: 'Test song',
                    enabled: state.connected,
                    onPressed: state.sendTestMusic,
                  ),
                  _action(
                    context,
                    icon: Icons.clear_all,
                    label: 'Clear cues',
                    enabled: state.connected,
                    onPressed: state.clearTestCues,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Test cues clear themselves after six seconds. They only write '
                'to the display; nothing is unlocked or started.',
                style: context.text.bodySmall!.copyWith(
                  color: context.colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const Gap(AppSpacing.section),
        SectionHeader(
          'Frames',
          trailing: Text(
            'newest last',
            style: context.text.labelMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        Segmented(
          labels: const ['All', 'Sent', 'Received', 'Events'],
          selected: _filter,
          onChanged: (index) => setState(() => _filter = index),
          height: 40,
        ),
        const Gap(AppSpacing.gap),
        if (visible.isEmpty)
          AppCard(
            child: Text(
              frames.isEmpty
                  ? 'No traffic yet. Connect the scooter or run an action above.'
                  : 'No entries match this filter.',
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (filtered.length > visible.length)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Showing the last ${visible.length} of ${filtered.length} entries',
                      style: context.text.labelSmall!.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                for (final frame in visible) _frameRow(context, frame),
              ],
            ),
          ),
        const Gap(AppSpacing.gap),
        Text(
          'Times are local. Raw frames include the bytes sent to the cluster '
          '(caller, song and directions). PINs, IMEI and VIN are never '
          'logged. The shared text file includes the scooter Bluetooth id '
          'and stays on your device until you send it.',
          style: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant.withValues(alpha: 0.8),
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _statusCard(BuildContext context, AppState state) {
    final firmware = state.tcuInfo['Firmware'];
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconCircle(
                icon: state.connected
                    ? Icons.bluetooth_connected
                    : Icons.bluetooth_disabled,
                background: state.connected
                    ? context.colors.primaryContainer
                    : context.colors.surfaceContainerHigh,
                color: state.connected
                    ? context.colors.onPrimaryContainer
                    : context.colors.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(state.scooterName, style: context.text.titleMedium),
                    Text(
                      state.scooterBleName ?? Fmt.none,
                      style: context.text.bodySmall!.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                state.linkPhase.name.toUpperCase(),
                style: context.text.labelSmall!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _status(
                  context,
                  label: 'Entries',
                  value: '${state.frames.length}',
                ),
              ),
              Expanded(
                child: _status(
                  context,
                  label: 'Firmware',
                  value: firmware ?? Fmt.none,
                ),
              ),
              Expanded(
                child: _status(
                  context,
                  label: 'Capture',
                  value: state.captureFrames ? 'On' : 'Paused',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statsCard(BuildContext context, AppState state) {
    final stats = state.stats;
    final cue = state.lastPhoneEvent;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.insights, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Stats · ${stats.length} tags',
                  style: context.text.titleSmall,
                ),
              ),
              Text(
                stats.isEmpty
                    ? Fmt.none
                    : _age(state.now, stats.last.updatedAt),
                style: context.text.labelSmall!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (stats.isEmpty)
            Text(
              'Waiting for tag 1 on 0x0402. Connect the scooter to probe all 13 tags.',
              style: context.text.bodySmall!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            )
          else
            for (final snapshot in stats)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 32,
                      child: Text(
                        '${snapshot.tag}',
                        style: context.text.labelMedium!.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        snapshot.summary,
                        style: context.text.bodySmall,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _age(state.now, snapshot.updatedAt),
                      style: context.text.labelSmall!.copyWith(
                        color: context.colors.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          if (stats.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'BMS tag 1 decode: ${state.telemetry.confidence.label} '
              '(VIDA VX2 reference mapping)',
              style: context.text.labelSmall!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
          if (cue != null) ...[
            const SizedBox(height: 10),
            Text(
              'Last phone cue: $cue · ${Fmt.logTime(state.lastPhoneEventAt!)}',
              style: context.text.labelSmall!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _age(DateTime now, DateTime at) {
    final seconds = now.difference(at).inSeconds;
    if (seconds < 2) return 'now';
    if (seconds < 60) return '${seconds}s';
    return '${seconds ~/ 60}m';
  }

  Widget _status(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodyMedium!.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _action(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool enabled = true,
  }) {
    return OutlinedButton.icon(
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  Widget _frameRow(BuildContext context, BleFrame frame) {
    final base = context.text.bodySmall!.copyWith(
      fontFamily: 'monospace',
      height: 1.4,
    );
    final color = frame.isError
        ? context.colors.error
        : switch (frame.direction) {
            BleFrameDirection.tx => context.colors.primary,
            BleFrameDirection.rx => context.colors.tertiary,
            BleFrameDirection.event => context.colors.onSurfaceVariant,
          };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: SelectableText.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${Fmt.logTime(frame.at)} ',
              style: base.copyWith(color: context.colors.onSurfaceVariant),
            ),
            TextSpan(
              text: '${frame.arrow} ',
              style: base.copyWith(color: color, fontWeight: FontWeight.w700),
            ),
            TextSpan(
              text: frame.label,
              style: base.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
            if (frame.bytes.isNotEmpty)
              TextSpan(
                text: '\n    ${frame.hex}',
                style: base.copyWith(
                  color: context.colors.onSurfaceVariant.withValues(alpha: 0.9),
                ),
              ),
            if (frame.detail.isNotEmpty)
              TextSpan(
                text: '\n    ${frame.detail}',
                style: base.copyWith(color: context.colors.onSurfaceVariant),
              ),
          ],
        ),
        style: base,
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context, AppState state) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear the log?'),
        content: Text(
          'This removes ${state.frames.length} captured entries from this '
          'phone. It cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.error,
              foregroundColor: context.colors.onError,
            ),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) state.clearFrames();
  }

  String _exportText(AppState state) {
    final buffer = StringBuffer()
      ..writeln('MyScooty communication log')
      ..writeln('Generated: ${Fmt.logStamp(DateTime.now())}')
      ..writeln('Scooter: ${state.scooterName}')
      ..writeln('Bluetooth name: ${state.scooterBleName ?? Fmt.none}')
      ..writeln('Bluetooth id: ${state.activeScooter?.id ?? Fmt.none}')
      ..writeln('Firmware: ${state.tcuInfo['Firmware'] ?? Fmt.none}')
      ..writeln('Link: ${state.linkPhase.name}')
      ..writeln('Entries: ${state.frames.length}')
      ..writeln('TX = phone → scooter, RX = scooter → phone')
      ..writeln('PINs, IMEI and VIN are never logged. Times are local.')
      ..writeln()
      ..writeln('Latest stats (tag, updated, summary, hex)');
    if (state.stats.isEmpty) {
      buffer.writeln('  none yet');
    } else {
      for (final snapshot in state.stats) {
        buffer.writeln(
          '  ${snapshot.tag} · ${Fmt.logStamp(snapshot.updatedAt)} · '
          '${snapshot.summary} · ${snapshot.hex}',
        );
      }
    }
    if (state.lastPhoneEvent != null) {
      buffer.writeln(
        'Last phone cue: ${state.lastPhoneEvent} at '
        '${Fmt.logStamp(state.lastPhoneEventAt!)}',
      );
    }
    buffer.writeln();
    for (final frame in state.frames) {
      buffer.writeln(frame.format(state.scooterBleName));
    }
    return buffer.toString();
  }

  Future<void> _shareLog(BuildContext context, AppState state) async {
    setState(() => _sharing = true);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-');
    final name = 'myscooty-comms-$stamp.txt';
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              Uint8List.fromList(utf8.encode(_exportText(state))),
              name: name,
              mimeType: 'text/plain',
            ),
          ],
          fileNameOverrides: [name],
          title: 'MyScooty communication log',
          subject: 'MyScooty communication log',
          text: '${state.scooterName} · ${state.frames.length} entries',
        ),
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Communication log ready to share')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share the log: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }
}
