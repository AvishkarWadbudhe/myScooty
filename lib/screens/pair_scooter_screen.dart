import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../logic/ble_address.dart';
import '../models/models.dart';
import '../services/vida_ble_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Scan, pick and pair a Vida TCU over Bluetooth.
class PairScooterScreen extends StatefulWidget {
  const PairScooterScreen({super.key});

  @override
  State<PairScooterScreen> createState() => _PairScooterScreenState();
}

class _PairScooterScreenState extends State<PairScooterScreen> {
  AppState? _state;
  bool _pairing = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state == null) {
      _state = AppScope.read(context);
      _state!.scan();
    }
  }

  @override
  void dispose() {
    _state?.stopScan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('Add a scooter'),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: StreamBuilder<List<DiscoveredScooter>>(
                stream: state.scanResults,
                builder: (context, snapshot) {
                  final results = snapshot.data ?? const <DiscoveredScooter>[];
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              AppCard(
                                child: Row(
                                  children: [
                                    IconCircle(
                                      icon: Icons.bluetooth_searching,
                                      background:
                                          context.colors.primaryContainer,
                                      color: context.colors.onPrimaryContainer,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            state.linkPhase ==
                                                    LinkPhase.connecting
                                                ? 'Connecting…'
                                                : 'Looking for Vida scooters',
                                            style: context.text.titleMedium,
                                          ),
                                          Text(
                                            'Key on, phone within range. '
                                            'Only plaintext telemetry is read.',
                                            style: context.text.bodySmall!
                                                .copyWith(
                                                  color: context
                                                      .colors
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => state.scan(),
                                      child: const Text('Scan'),
                                    ),
                                  ],
                                ),
                              ),
                              const Gap(10),
                              OutlinedButton.icon(
                                onPressed: _pairing ? null : _pairManual,
                                icon: const Icon(Icons.tag, size: 18),
                                label: const Text(
                                  'Connect by Bluetooth address',
                                ),
                              ),
                              if (_error != null) ...[
                                const Gap(AppSpacing.gap),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: context.colors.errorContainer,
                                    borderRadius: BorderRadius.circular(
                                      AppShapes.tile,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.error_outline,
                                        size: 18,
                                        color: context.colors.onErrorContainer,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _error!,
                                          style: context.text.bodySmall!
                                              .copyWith(
                                                color: context
                                                    .colors
                                                    .onErrorContainer,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const Gap(AppSpacing.gap),
                              if (results.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.only(top: 24),
                                  child: EmptyState(
                                    icon: Icons.bluetooth,
                                    title: 'Searching…',
                                    message:
                                        'Scooters appear here with their HMC '
                                        'Bluetooth name. If yours is already '
                                        'connected to another app or in '
                                        'Bluetooth settings, close that app or '
                                        'unpair it there, then scan again. '
                                        'You can also connect by address above.',
                                  ),
                                )
                              else
                                for (final found in results)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Pressable(
                                      onTap: _pairing
                                          ? null
                                          : () => _pair(found),
                                      child: Container(
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          color:
                                              context.colors.surfaceContainer,
                                          borderRadius: BorderRadius.circular(
                                            AppShapes.tile,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            IconCircle(
                                              icon: Icons.electric_scooter,
                                              background: context
                                                  .colors
                                                  .primaryContainer,
                                              color: context
                                                  .colors
                                                  .onPrimaryContainer,
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    found.name,
                                                    style:
                                                        context.text.titleSmall,
                                                  ),
                                                  Text(
                                                    found.advertising &&
                                                            found.rssi != null
                                                        ? '${found.id} · ${found.rssi} dBm'
                                                        : found.connected
                                                        ? '${found.id} · connected on this phone'
                                                        : '${found.id} · paired, not advertising',
                                                    style: context
                                                        .text
                                                        .bodySmall!
                                                        .copyWith(
                                                          color: context
                                                              .colors
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Icon(
                                              Icons.add_circle_outline,
                                              color: context.colors.primary,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pair(DiscoveredScooter found) async {
    final nameController = TextEditingController(text: found.name);
    final pinController = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pair scooter'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'My Vida',
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pinController,
              decoration: const InputDecoration(
                labelText: 'Bluetooth PIN (optional)',
                hintText: 'Only if the scooter asks',
              ),
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 8,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            Text(
              'The PIN is stored only on this phone and never logged.',
              style: context.text.bodySmall!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Pair'),
          ),
        ],
      ),
    );
    if (result != true) {
      nameController.dispose();
      pinController.dispose();
      return;
    }
    final name = nameController.text.trim();
    final pin = pinController.text.trim();
    nameController.dispose();
    pinController.dispose();
    if (!mounted) return;
    setState(() {
      _pairing = true;
      _error = null;
    });
    final ok = await _state!.pairScooter(
      found: found,
      nickname: name,
      pin: pin.isEmpty ? null : pin,
    );
    if (!mounted) return;
    setState(() => _pairing = false);
    if (ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$name connected')));
    } else {
      setState(() {
        _error =
            _state!.linkError ?? 'Could not pair. Keep the key on and retry.';
      });
      _state!.scan();
    }
  }

  Future<void> _pairManual() async {
    final addressController = TextEditingController();
    final nameController = TextEditingController();
    final pinController = TextEditingController();
    String? error;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Connect by address'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: addressController,
                  autocorrect: false,
                  enableSuggestions: false,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Bluetooth address',
                    hintText: 'AA:BB:CC:DD:EE:FF',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Name (optional)',
                    hintText: 'My Vida',
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pinController,
                  decoration: const InputDecoration(
                    labelText: 'Bluetooth PIN (optional)',
                    hintText: 'Only if the scooter asks',
                  ),
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: 8,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (normalizeBluetoothAddress(addressController.text) == null) {
                  setDialogState(
                    () =>
                        error = 'Enter a valid address, e.g. AA:BB:CC:DD:EE:FF',
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Connect'),
            ),
          ],
        ),
      ),
    );

    final address = addressController.text.trim();
    final name = nameController.text.trim();
    final pin = pinController.text.trim();
    addressController.dispose();
    nameController.dispose();
    pinController.dispose();
    if (result != true || !mounted) return;
    setState(() {
      _pairing = true;
      _error = null;
    });
    final ok = await _state!.pairManualAddress(
      address: address,
      nickname: name,
      pin: pin.isEmpty ? null : pin,
    );
    if (!mounted) return;
    setState(() => _pairing = false);
    if (ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${name.isEmpty ? 'Scooter' : name} connected')),
      );
    } else {
      setState(() {
        _error =
            _state!.linkError ??
            'Could not connect. Check the address, close other Bluetooth '
                'apps and retry.';
      });
      _state!.scan();
    }
  }
}
