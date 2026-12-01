import 'package:material_ui/material_ui.dart';

import '../core/background.dart';
import '../core/background_service.dart';
import '../core/platform_files.dart';
import '../core/repository.dart';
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
  String? error;
  bool busy = false;
  int generation = 0;
  double? opacityDraft;
  double? blurDraft;
  @override
  void dispose() {
    service.invalidate();
    url.dispose();
    super.dispose();
  }

  Future<bool> perform(Future<void> Function() action) async {
    final current = ++generation;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      return true;
    } catch (e) {
      if (mounted && current == generation) {
        setState(
          () => error = e is FormatException ? e.message : '背景未更新，已保留原图片',
        );
      }
      return false;
    } finally {
      if (mounted && current == generation) setState(() => busy = false);
    }
  }

  BackgroundSettings withDrafts(BackgroundSettings settings) =>
      settings.copyWith(
        opacity: opacityDraft ?? settings.opacity,
        blur: blurDraft ?? settings.blur,
      );

  /// Persists only the slider fields selected at the end of one interaction.
  /// The draft stays visible meanwhile so a slow earlier commit cannot pull
  /// the thumb back or replace a newer draft, and a queued write cannot carry
  /// an older scope/fit over a dropdown change.
  Future<void> persist({double? opacity, double? blur}) async {
    if (opacity == null && blur == null) return;
    setState(() {
      if (opacity != null) opacityDraft = opacity;
      if (blur != null) blurDraft = blur;
    });
    final ok = await perform(
      () => service.configurePatch(opacity: opacity, blur: blur),
    );
    if (!mounted || !ok) return;
    setState(() {
      if (opacity != null && opacityDraft == opacity) opacityDraft = null;
      if (blur != null && blurDraft == blur) blurDraft = null;
    });
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.repository.appearance,
    builder: (context, appearance, _) {
      final settings = appearance.background;
      final preview = withDrafts(settings);
      return SettingsGroup(
        title: '自定义背景',
        description: '图片保存在本机。在线图片仅在点击应用时下载。',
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
                child: const Text('选择本机图片'),
              ),
              TextButton(
                onPressed: () => perform(service.clear),
                child: const Text('移除背景'),
              ),
            ],
          ),
          TextField(
            key: const Key('background-url'),
            controller: url,
            decoration: const InputDecoration(
              labelText: '在线图片 URL',
              hintText: 'https://…/image.png',
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: () => perform(() => service.fromUrl(url.text)),
              child: const Text('应用在线图片'),
            ),
          ),
          if (busy) const Text('正在读取与验证图片…'),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (settings.enabled) ...[
            SizedBox(
              height: 140,
              child: BackgroundSurface(
                repository: widget.repository,
                settings: preview,
                terminal: preview.scope == BackgroundScope.terminal,
                child: const Center(child: Text('背景预览 · Terminal 0123456789')),
              ),
            ),
            SettingsRow(
              label: '不透明度 ${(preview.opacity * 100).round()}%',
              control: Slider(
                value: preview.opacity,
                onChanged: (v) => setState(() => opacityDraft = v),
                onChangeEnd: (v) => persist(opacity: v),
              ),
            ),
            SettingsRow(
              label: '模糊 ${preview.blur.round()} px',
              control: Slider(
                value: preview.blur,
                max: 24,
                onChanged: (v) => setState(() => blurDraft = v),
                onChangeEnd: (v) => persist(blur: v),
              ),
            ),
            DropdownButtonFormField<BackgroundScope>(
              initialValue: settings.scope,
              decoration: const InputDecoration(labelText: '应用范围'),
              items: BackgroundScope.values
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(switch (s) {
                        BackgroundScope.workspace => '工作台',
                        BackgroundScope.terminal => '终端',
                        BackgroundScope.both => '工作台与终端',
                      }),
                    ),
                  )
                  .toList(),
              onChanged: (s) {
                if (s != null) {
                  perform(() => service.configurePatch(scope: s));
                }
              },
            ),
            DropdownButtonFormField<BackgroundFit>(
              initialValue: settings.fit,
              decoration: const InputDecoration(labelText: '显示方式'),
              items: BackgroundFit.values
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(switch (s) {
                        BackgroundFit.cover => '填充',
                        BackgroundFit.contain => '适应',
                        BackgroundFit.tile => '平铺',
                      }),
                    ),
                  )
                  .toList(),
              onChanged: (s) {
                if (s != null) {
                  perform(() => service.configurePatch(fit: s));
                }
              },
            ),
          ],
        ],
      );
    },
  );
}
