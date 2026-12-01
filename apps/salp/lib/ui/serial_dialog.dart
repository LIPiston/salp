import 'package:material_ui/material_ui.dart';

import '../core/serial.dart';
import '../core/serial_profile.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'dialogs.dart';
export '../core/serial_profile.dart';

class SerialDialog extends StatefulWidget {
  const SerialDialog({super.key, required this.repository});
  final Repository repository;
  @override
  State<SerialDialog> createState() => _SerialDialogState();
}

class _SerialDialogState extends State<SerialDialog> {
  late final authority = widget.repository.epoch;
  final name = TextEditingController();
  bool busy = false;
  final path = TextEditingController(),
      baud = TextEditingController(text: '115200');
  int bits = 8, stopBits = 1, parity = 0, flow = 0;
  List<String> ports = [];
  Object? error;
  @override
  void initState() {
    super.initState();
    refresh();
  }

  void refresh() {
    try {
      ports = SerialConnection.listPorts();
      error = null;
    } catch (e) {
      error = e;
    }
  }

  @override
  void dispose() {
    name.dispose();
    path.dispose();
    baud.dispose();
    super.dispose();
  }

  SerialSettings settings() {
    final value = SerialSettings(
      path.text.trim(),
      int.tryParse(baud.text) ?? 0,
      bits,
      stopBits,
      parity,
      flow,
    );
    value.validate();
    return value;
  }

  void load(String label) {
    try {
      widget.repository.checkAuthority(authority);
      final value = SerialSettings.fromJson(
        widget.repository.serialProfiles[label]!,
      );
      setState(() {
        name.text = label;
        path.text = value.path;
        baud.text = '${value.baud}';
        bits = value.bits;
        stopBits = value.stopBits;
        parity = value.parity;
        flow = value.flow;
        error = null;
      });
    } catch (_) {
      setState(
        () => error = LocalizedException((l10n) => l10n.auxSerialLoadFailed),
      );
    }
  }

  Future<void> save() async {
    setState(() => busy = true);
    try {
      final label = name.text.trim(), value = settings();
      final l10n = context.l10n;
      if (widget.repository.serialProfiles.containsKey(label) &&
          !await confirmDialog(
            context,
            l10n.auxSerialReplaceTitle,
            l10n.auxSerialReplaceBody(label),
          )) {
        return;
      }
      if (!mounted) return;
      await widget.repository.saveSerialProfile(label, value, authority);
      if (mounted) {
        setState(
          () => error = LocalizedException((l10n) => l10n.auxSerialSaved),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e
              : LocalizedException((l10n) => l10n.auxSerialSaveFailed),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove(String label) async {
    final l10n = context.l10n;
    if (!await confirmDialog(
      context,
      l10n.auxSerialDeleteTitle,
      l10n.auxSerialDeleteBody(label),
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    try {
      await widget.repository.removeSerialProfile(label, authority);
      if (mounted) setState(() => error = null);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              error = LocalizedException((l10n) => l10n.auxSerialDeleteFailed),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget choice(
    String field,
    String label,
    int value,
    Map<int, String> options,
    ValueChanged<int> update,
  ) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: DropdownButtonFormField<int>(
      key: ValueKey('$field:$value'),
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: options.entries
          .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
          .toList(),
      onChanged: busy ? null : (v) => setState(() => update(v!)),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.auxSerialTitle),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.auxSerialIntro),
              for (final label in widget.repository.serialProfiles.keys)
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: busy ? null : () => load(label),
                        child: Text(l10n.auxSerialLoad(label)),
                      ),
                    ),
                    IconButton(
                      onPressed: busy ? null : () => remove(label),
                      tooltip: l10n.auxSerialDeleteProfile(label),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              TextField(
                controller: name,
                enabled: !busy,
                decoration: InputDecoration(
                  labelText: l10n.auxSerialProfileName,
                ),
              ),
              OutlinedButton(
                onPressed: busy ? null : save,
                child: Text(l10n.auxSerialSaveProfile),
              ),
              Row(
                children: [
                  Expanded(child: Text(l10n.auxSerialChooseDevice)),
                  IconButton(
                    onPressed: busy ? null : () => setState(refresh),
                    icon: const Icon(Icons.refresh),
                    tooltip: l10n.auxSerialRefreshDevices,
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: ports
                    .map(
                      (p) => ActionChip(
                        label: Text(p),
                        onPressed: busy
                            ? null
                            : () => setState(() => path.text = p),
                      ),
                    )
                    .toList(),
              ),
              TextField(
                enabled: !busy,
                controller: path,
                decoration: InputDecoration(
                  labelText: l10n.auxSerialDevicePath,
                  hintText: l10n.auxSerialDeviceHint,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                enabled: !busy,
                controller: baud,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l10n.auxSerialBaud),
              ),
              choice('data-bits', l10n.auxSerialDataBits, bits, {
                5: '5',
                6: '6',
                7: '7',
                8: '8',
              }, (v) => bits = v),
              choice('stop-bits', l10n.auxSerialStopBits, stopBits, {
                1: '1',
                2: '2',
              }, (v) => stopBits = v),
              choice('parity', l10n.auxSerialParity, parity, {
                0: l10n.auxSerialNone,
                1: l10n.auxSerialOdd,
                2: l10n.auxSerialEven,
                3: l10n.auxSerialMark,
                4: l10n.auxSerialSpace,
              }, (v) => parity = v),
              choice('flow', l10n.auxSerialFlow, flow, {
                0: l10n.auxSerialNone,
                1: 'XON/XOFF',
                2: 'RTS/CTS',
              }, (v) => flow = v),
              if (error != null) Text('$error'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l10n.auxCommonCancel),
        ),
        FilledButton(
          onPressed: busy
              ? null
              : () {
                  try {
                    widget.repository.checkAuthority(authority);
                    Navigator.pop(context, settings());
                  } catch (_) {
                    setState(
                      () => error = LocalizedException(
                        (l10n) => l10n.auxSerialInvalid,
                      ),
                    );
                  }
                },
          child: Text(l10n.auxSerialOpen),
        ),
      ],
    );
  }
}
