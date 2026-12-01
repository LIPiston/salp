import 'package:material_ui/material_ui.dart';

import '../core/background.dart';
import '../core/background_service.dart';
import '../core/platform_files.dart';
import '../core/repository.dart';
import '../l10n/localization.dart';
import 'background_surface.dart';
import 'settings_components.dart';

class BackgroundSettingsPanel extends StatefulWidget {
  const BackgroundSettingsPanel({super.key, required this.repository});
  final Repository repository;
  @override
  State<BackgroundSettingsPanel> createState() =>
      _BackgroundSettingsPanelState();
}

class _BackgroundSettingsPanelState extends State<BackgroundSettingsPanel> {
  late final service = BackgroundService(widget.repository);
  late final url = TextEditingController(
    text: widget.repository.appearance.value.background.url,
  );
  Object? error;
  bool busy = false;
  int generation = 0;
  @override
  void dispose() {
    service.invalidate();
    url.dispose();
    super.dispose();
  }

  Future<void> perform(Future<void> Function() action) async {
    final current = ++generation;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted && current == generation) {
        setState(
          () => error = e is FormatException
              ? e
              : LocalizedException((l10n) => l10n.auxBackgroundUpdateFailed),
        );
      }
    } finally {
      if (mounted && current == generation) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.repository.appearance,
    builder: (context, appearance, _) {
      final l10n = context.l10n;
      final settings = appearance.background;
      return SettingsGroup(
        title: l10n.auxBackgroundTitle,
        description: l10n.auxBackgroundDescription,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => perform(() async {
                  final request = generation;
                  service.invalidate();
                  final selected = await PlatformFiles.pickFile();
                  if (selected != null && mounted && request == generation) {
                    await service.fromStream(selected.readAsByteStream());
                  }
                }),
                child: Text(l10n.auxBackgroundChooseImage),
              ),
              TextButton(
                onPressed: () => perform(service.clear),
                child: Text(l10n.auxBackgroundRemove),
              ),
            ],
          ),
          TextField(
            key: const Key('background-url'),
            controller: url,
            decoration: InputDecoration(
              labelText: l10n.auxBackgroundUrlLabel,
              hintText: l10n.auxBackgroundUrlHint,
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: () => perform(() => service.fromUrl(url.text)),
              child: Text(l10n.auxBackgroundApplyUrl),
            ),
          ),
          if (busy) Text(l10n.auxBackgroundLoading),
          if (error != null)
            Text(
              '$error',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (settings.enabled) ...[
            SizedBox(
              height: 140,
              child: BackgroundSurface(
                repository: widget.repository,
                terminal: settings.scope == BackgroundScope.terminal,
                child: Center(child: Text(l10n.auxBackgroundPreview)),
              ),
            ),
            SettingsRow(
              label: l10n.auxBackgroundOpacity(
                (settings.opacity * 100).round(),
              ),
              control: Slider(
                value: settings.opacity,
                onChanged: (v) => perform(
                  () => service.configure(settings.copyWith(opacity: v)),
                ),
              ),
            ),
            SettingsRow(
              label: l10n.auxBackgroundBlur(settings.blur.round()),
              control: Slider(
                value: settings.blur,
                max: 24,
                onChanged: (v) => perform(
                  () => service.configure(settings.copyWith(blur: v)),
                ),
              ),
            ),
            DropdownButtonFormField<BackgroundScope>(
              initialValue: settings.scope,
              decoration: InputDecoration(
                labelText: l10n.auxBackgroundScopeLabel,
              ),
              items: BackgroundScope.values
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(switch (s) {
                        BackgroundScope.workspace =>
                          l10n.auxBackgroundScopeWorkspace,
                        BackgroundScope.terminal =>
                          l10n.auxBackgroundScopeTerminal,
                        BackgroundScope.both => l10n.auxBackgroundScopeBoth,
                      }),
                    ),
                  )
                  .toList(),
              onChanged: (s) {
                if (s != null) {
                  perform(() => service.configure(settings.copyWith(scope: s)));
                }
              },
            ),
            DropdownButtonFormField<BackgroundFit>(
              initialValue: settings.fit,
              decoration: InputDecoration(
                labelText: l10n.auxBackgroundFitLabel,
              ),
              items: BackgroundFit.values
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(switch (s) {
                        BackgroundFit.cover => l10n.auxBackgroundFitCover,
                        BackgroundFit.contain => l10n.auxBackgroundFitContain,
                        BackgroundFit.tile => l10n.auxBackgroundFitTile,
                      }),
                    ),
                  )
                  .toList(),
              onChanged: (s) {
                if (s != null) {
                  perform(() => service.configure(settings.copyWith(fit: s)));
                }
              },
            ),
          ],
        ],
      );
    },
  );
}
