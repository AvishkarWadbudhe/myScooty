import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'communication_log_screen.dart';
import 'pair_scooter_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AppScreen(
      title: 'More',
      subtitle: state.scooterName,
      children: [
        SectionHeader(
          'Scooter',
          trailing: TextButton(
            onPressed: () => _openPairing(context),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Add'),
          ),
        ),
        if (state.scooters.isEmpty)
          AppCard(
            onTap: () => _openPairing(context),
            child: Row(
              children: [
                IconCircle(
                  icon: Icons.bluetooth_searching,
                  background: context.colors.primaryContainer,
                  color: context.colors.onPrimaryContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pair a Vida TCU', style: context.text.titleSmall),
                      Text(
                        'Scan nearby scooters over Bluetooth LE',
                        style: context.text.bodySmall!.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          )
        else ...[
          ListGroup(
            children: [
              for (final scooter in state.scooters)
                ListRow(
                  title: scooter.name,
                  supporting: scooter.bleName,
                  icon: Icons.electric_scooter,
                  iconBackground: scooter.id == state.activeScooterId
                      ? context.colors.primaryContainer
                      : context.colors.surfaceContainerHigh,
                  iconColor: scooter.id == state.activeScooterId
                      ? context.colors.onPrimaryContainer
                      : context.colors.onSurfaceVariant,
                  onTap: () => _rename(context, state, scooter),
                  trailing: scooter.id == state.activeScooterId && state.linked
                      ? Icon(
                          Icons.bluetooth_connected,
                          color: context.colors.primary,
                          size: 20,
                        )
                      : scooter.id == state.activeScooterId
                      ? Text(
                          'Active',
                          style: context.text.labelSmall!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        )
                      : null,
                ),
              ListRow(
                title: 'Add another scooter',
                supporting: 'Pair a second Vida',
                icon: Icons.add,
                onTap: () => _openPairing(context),
              ),
            ],
          ),
          const Gap(AppSpacing.gap),
          Row(
            children: [
              if (state.connected)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => state.disconnect(),
                    icon: const Icon(Icons.link_off, size: 18),
                    label: const Text('Disconnect'),
                  ),
                )
              else
                Expanded(
                  child: FilledButton.icon(
                    onPressed: state.activeScooter == null
                        ? null
                        : () => state.connectActive(),
                    icon: const Icon(Icons.bluetooth, size: 18),
                    label: Text(
                      state.linkPhase == LinkPhase.connecting
                          ? 'Connecting…'
                          : 'Connect',
                    ),
                  ),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _showLinkInfo(context, state),
                  child: const Text('Details'),
                ),
              ),
            ],
          ),
        ],
        const Gap(AppSpacing.section),
        SectionHeader('Display & handlebar'),
        ListGroup(
          children: [
            SwitchRow(
              title: 'Driving directions',
              supporting: 'Mirror Google Maps turns to the cluster',
              icon: Icons.navigation,
              value: state.isEnabled(Feature.directions),
              onChanged: (value) => state.setFeature(Feature.directions, value),
            ),
            SwitchRow(
              title: 'Now playing',
              supporting: 'Show song and controls on the cluster',
              icon: Icons.music_note,
              value: state.isEnabled(Feature.music),
              onChanged: (value) => state.setFeature(Feature.music, value),
            ),
            SwitchRow(
              title: 'Calls',
              supporting: 'Show incoming calls and caller names',
              icon: Icons.phone_in_talk,
              value: state.isEnabled(Feature.calls),
              onChanged: (value) => state.setFeature(Feature.calls, value),
            ),
            SwitchRow(
              title: 'Handlebar buttons',
              supporting: 'Accept calls and control playback',
              icon: Icons.settings_remote,
              value: state.isEnabled(Feature.handlebar),
              onChanged: (value) => state.setFeature(Feature.handlebar, value),
            ),
            SwitchRow(
              title: 'Reconnect automatically',
              supporting: 'Reconnect when the scooter comes back in range',
              icon: Icons.sync,
              value: state.isEnabled(Feature.autoConnect),
              onChanged: (value) =>
                  state.setFeature(Feature.autoConnect, value),
            ),
            ListRow(
              title: 'Notification access',
              supporting: state.notificationAccess
                  ? 'Allowed · directions are mirrored'
                  : 'Needed to read directions',
              icon: state.notificationAccess
                  ? Icons.notifications_active
                  : Icons.notifications_off,
              trailing: state.notificationAccess
                  ? Icon(Icons.check, color: context.colors.primary)
                  : const Icon(Icons.chevron_right),
              onTap: state.notificationAccess
                  ? null
                  : () async {
                      await state.openNotificationAccessSettings();
                      await Future<void>.delayed(const Duration(seconds: 1));
                      await state.refreshNotificationAccess();
                    },
            ),
            ListRow(
              title: 'Display setup complete',
              supporting: 'Hide the first-run cluster walkthrough',
              icon: Icons.checklist,
              trailingText: state.displaySetupDone ? 'Yes' : 'No',
              onTap: () => state.setDisplaySetupDone(!state.displaySetupDone),
            ),
          ],
        ),
        const Gap(AppSpacing.section),
        _rideModeCard(context, state),
        const Gap(AppSpacing.section),
        _appearanceCard(context, state),
        const Gap(AppSpacing.section),
        SectionHeader('Charging'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.battery_charging_full,
                    size: 20,
                    color: context.colors.primary,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Charge target')),
                  Text(
                    '${state.chargeTarget}%',
                    style: context.text.titleMedium!.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Segmented(
                labels: const ['80%', '90%', '100%'],
                selected: switch (state.chargeTarget) {
                  90 => 1,
                  100 => 2,
                  _ => 0,
                },
                onChanged: (index) =>
                    state.setChargeTarget(const [80, 90, 100][index]),
                height: 40,
              ),
              const SizedBox(height: 8),
              Text(
                'An 80% target is kinder to the pack for daily riding.',
                style: context.text.bodySmall!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const Gap(AppSpacing.section),
        SectionHeader('Alerts'),
        ListGroup(
          children: [
            for (final alert in AppAlert.values)
              SwitchRow(
                title: _alertLabel(alert),
                supporting: _alertDetail(alert),
                icon: _alertIcon(alert),
                value: state.alertEnabled(alert),
                onChanged: (value) => state.setAlert(alert, value),
              ),
          ],
        ),
        const Gap(AppSpacing.section),
        SectionHeader('Data & about'),
        ListGroup(
          children: [
            ListRow(
              title: 'Connection log',
              supporting: state.logLines.isEmpty
                  ? 'No activity yet'
                  : '${state.logLines.length} lines',
              icon: Icons.receipt_long,
              onTap: () => _showLog(context, state),
            ),
            ListRow(
              title: 'Communication log',
              supporting: state.frames.isEmpty
                  ? 'Record raw scooter traffic and share it'
                  : '${state.frames.length} frames · ${state.captureFrames ? 'capturing' : 'paused'}',
              icon: Icons.swap_horiz,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const CommunicationLogScreen(),
                ),
              ),
            ),
            ListRow(
              title: 'Location for rides',
              supporting: state.locationMessage,
              icon: Icons.location_on_outlined,
              onTap: state.locationReady ? null : state.fixLocation,
            ),
            ListRow(
              title: 'Export backup',
              supporting:
                  '${state.rides.length} rides · '
                  '${state.chargingSessions.length} charges',
              icon: Icons.backup_outlined,
              onTap: () => _exportBackup(context, state),
            ),
            ListRow(
              title: 'Restore backup',
              supporting: 'Replace local history from a backup file',
              icon: Icons.restore,
              onTap: () => _restoreBackup(context, state),
            ),
            ListRow(
              title: 'Delete recorded rides',
              supporting: '${state.rides.length} rides on this phone',
              icon: Icons.delete_outline,
              onTap: () => _confirmClearRides(context, state),
            ),
            ListRow(
              title: 'Replay onboarding',
              supporting: 'See the introduction again',
              icon: Icons.restart_alt,
              onTap: () => state.replayOnboarding(),
            ),
            ListRow(
              title: 'About MyScooty',
              supporting: 'Version 1.0.0',
              icon: Icons.info_outline,
              onTap: () => _showAbout(context),
            ),
          ],
        ),
        const Gap(AppSpacing.l),
        Center(
          child: Text(
            'MyScooty is an independent companion app.\n'
            'Not affiliated with Hero MotoCorp or Vida.',
            textAlign: TextAlign.center,
            style: context.text.labelSmall!.copyWith(
              color: context.colors.onSurfaceVariant.withValues(alpha: 0.65),
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }

  Widget _rideModeCard(BuildContext context, AppState state) {
    final current = state.rideMode;
    final auto = state.rideModeIsAuto;
    final modes = <RideMode?>[null, ...RideMode.values];
    final selected = auto ? 0 : RideMode.values.indexOf(current) + 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Ride mode',
          trailing: Text(
            auto
                ? 'Auto${state.reportedRideMode == null ? '' : ' · ${current.label}'}'
                : '${current.label} · ${current.topSpeedKmh} km/h',
            style: context.text.labelMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        AppCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Segmented(
                labels: const ['Auto', 'Eco', 'Ride', 'Sport'],
                selected: selected,
                height: 42,
                onChanged: (index) => state.setRideMode(modes[index]),
              ),
              const SizedBox(height: 10),
              Text(
                auto
                    ? 'Range follows the mode or speed limit reported by the '
                          'scooter. Pick a mode to override it.'
                    : '${current.label} assumes a ${current.topSpeedKmh} km/h '
                          'top speed, so range is scaled from the Eco baseline.',
                style: context.text.bodySmall!.copyWith(
                  color: context.colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _appearanceCard(BuildContext context, AppState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Appearance',
          trailing: Text(
            '${state.themeMode.label} · ${state.accentTheme.label}',
            style: context.text.labelMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        AppCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconCircle(
                    icon: Icons.brightness_6,
                    background: context.colors.primaryContainer,
                    color: context.colors.onPrimaryContainer,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Light or dark', style: context.text.bodyLarge),
                        Text(
                          'Match the phone or pick one for night rides',
                          style: context.text.bodySmall!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Segmented(
                labels: const ['System', 'Light', 'Dark'],
                selected: state.themeMode.index,
                height: 42,
                onChanged: (index) =>
                    state.setThemeMode(AppThemeMode.values[index]),
              ),
              const SizedBox(height: 18),
              Text(
                'Accent colour',
                style: context.text.labelMedium!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final accent in AccentTheme.values)
                    _AccentSwatch(
                      accent: accent,
                      selected: accent == state.accentTheme,
                      onTap: () => state.setAccentTheme(accent),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  IconCircle(
                    icon: Icons.gradient,
                    background: context.colors.surfaceContainerHigh,
                    color: context.colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Gradient colours', style: context.text.bodyLarge),
                        Text(
                          'Blend the accent across heroes and the logo',
                          style: context.text.bodySmall!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: state.useGradients,
                    onChanged: state.setUseGradients,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _openPairing(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const PairScooterScreen()));
  }

  Future<void> _rename(
    BuildContext context,
    AppState state,
    SavedScooter scooter,
  ) async {
    final controller = TextEditingController(text: scooter.name);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename scooter'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
          textCapitalization: TextCapitalization.words,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop(controller.text.trim());
            },
            child: const Text('Save'),
          ),
          if (!state.connected)
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await state.removeScooter(scooter.id);
              },
              style: TextButton.styleFrom(
                foregroundColor: context.colors.error,
              ),
              child: const Text('Forget'),
            ),
        ],
      ),
    );
    controller.dispose();
    if (result != null && result.isNotEmpty) {
      await state.renameScooter(scooter.id, result);
    }
  }

  void _showLinkInfo(BuildContext context, AppState state) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          20 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Connection details', style: context.text.titleLarge),
            const SizedBox(height: 12),
            _InfoRow(
              label: 'Status',
              value: state.connected ? 'Connected' : 'Offline',
            ),
            _InfoRow(
              label: 'Bluetooth name',
              value: state.scooterBleName ?? Fmt.none,
            ),
            for (final entry in state.tcuInfo.entries)
              _InfoRow(label: entry.key, value: entry.value),
            _InfoRow(
              label: 'Services',
              value: 'Info, cluster, stats · read only',
            ),
            const SizedBox(height: 8),
            Text(
              'MyScooty subscribes to plaintext telemetry only. It does not use '
              'the encrypted command interface and cannot unlock or start the '
              'scooter.',
              style: context.text.bodySmall!.copyWith(
                color: context.colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showLog(BuildContext context, AppState state) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          20 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Connection log', style: context.text.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Newest last. PINs are never logged.',
              style: context.text.bodySmall!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    state.logLines.isEmpty
                        ? 'No activity yet.'
                        : state.logLines.join('\n'),
                    style: context.text.bodySmall!.copyWith(
                      fontFamily: 'monospace',
                      height: 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportBackup(BuildContext context, AppState state) async {
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-');
    final name = 'myscooty-backup-$stamp.json';
    try {
      final bytes = Uint8List.fromList(utf8.encode(state.exportBackupJson()));
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: name, mimeType: 'application/json'),
          ],
          fileNameOverrides: [name],
          title: 'MyScooty backup',
          subject: 'MyScooty backup',
          text:
              '${state.rides.length} rides · '
              '${state.chargingSessions.length} charges',
        ),
      );
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Backup ready to share')));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not export backup: $error')),
        );
      }
    }
  }

  Future<void> _restoreBackup(BuildContext context, AppState state) async {
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Restore MyScooty backup',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (files.isEmpty) return;
      final bytes = await files.single.readAsBytes();
      final text = utf8.decode(bytes);
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restore this backup?'),
          content: const Text(
            'Rides, charging history, parked spot and settings on this phone '
            'will be replaced. Bluetooth PINs are not included in backups.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await state.restoreBackup(text);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Backup restored')));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not restore backup: $error')),
        );
      }
    }
  }

  Future<void> _confirmClearRides(BuildContext context, AppState state) async {
    if (state.rides.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No rides to delete')));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all rides?'),
        content: Text(
          'This removes ${state.rides.length} rides from this phone. '
          'It cannot be undone.',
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
            child: const Text('Delete all'),
          ),
        ],
      ),
    );
    if (confirmed == true) await state.clearRides();
  }

  void _showAbout(BuildContext context) {
    showAboutDialog(
      context: context,
      applicationName: 'MyScooty',
      applicationVersion: '1.0.0',
      applicationIcon: const Padding(
        padding: EdgeInsets.only(right: 12),
        child: BrandMark(size: 48),
      ),
      applicationLegalese:
          'A calm companion for Hero Vida scooters.\n\n'
          'Not affiliated with, endorsed by or connected to Hero MotoCorp '
          'or Vida. Hero and Vida are trademarks of their respective owners.',
      children: [
        const SizedBox(height: 12),
        Text(
          'Telemetry is read from the scooter over Bluetooth LE. Rides are '
          'recorded from this phone\'s GPS. Nothing is uploaded.',
          style: context.text.bodySmall,
        ),
      ],
    );
  }

  static String _alertLabel(AppAlert alert) => switch (alert) {
    AppAlert.range => 'Low range warning',
    AppAlert.chargeTarget => 'Charge target reached',
    AppAlert.chargeStopped => 'Charging stopped early',
    AppAlert.parking => 'Parking spot saved',
    AppAlert.messageSender => 'Read out message senders',
  };

  static String _alertDetail(AppAlert alert) => switch (alert) {
    AppAlert.range => 'When range is short for your route',
    AppAlert.chargeTarget => 'When the pack reaches your target',
    AppAlert.chargeStopped => 'If charging ends before full',
    AppAlert.parking => 'When the scooter stops for a while',
    AppAlert.messageSender => 'Names for incoming messages',
  };

  static IconData _alertIcon(AppAlert alert) => switch (alert) {
    AppAlert.range => Icons.route,
    AppAlert.chargeTarget => Icons.battery_charging_full,
    AppAlert.chargeStopped => Icons.power_off,
    AppAlert.parking => Icons.local_parking,
    AppAlert.messageSender => Icons.message,
  };
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final AccentTheme accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = paletteFor(accent);
    return Pressable(
      onTap: onTap,
      scale: 0.92,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              gradient: palette.gradient,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: selected
                    ? context.colors.onSurface
                    : context.colors.outlineVariant,
                width: selected ? 2.5 : 1,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: palette.seed.withValues(alpha: 0.35),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: selected
                ? Icon(Icons.check_rounded, size: 22, color: palette.heroInk)
                : null,
          ),
          const SizedBox(height: 4),
          Text(
            accent.label,
            style: context.text.labelSmall!.copyWith(
              color: selected
                  ? context.colors.onSurface
                  : context.colors.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(value, style: context.text.bodyMedium)),
        ],
      ),
    );
  }
}
