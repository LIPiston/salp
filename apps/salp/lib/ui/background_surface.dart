import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/background.dart';
import '../core/repository.dart';

class BackgroundSurface extends StatelessWidget {
  const BackgroundSurface({
    super.key,
    required this.repository,
    required this.child,
    this.terminal = false,
  });
  final Repository repository;
  final Widget child;
  final bool terminal;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: repository.appearance,
    builder: (context, appearance, _) {
      final settings = appearance.background;
      if (!settings.applies(terminal)) return child;
      return ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: ClipRect(
                    child: Opacity(
                      opacity: settings.opacity,
                      child: ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: settings.blur,
                          sigmaY: settings.blur,
                        ),
                        child: Image.file(
                          File(
                            '${repository.directory.path}/backgrounds/${settings.file}',
                          ),
                          fit: settings.fit == BackgroundFit.cover
                              ? BoxFit.cover
                              : BoxFit.contain,
                          repeat: settings.fit == BackgroundFit.tile
                              ? ImageRepeat.repeat
                              : ImageRepeat.noRepeat,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      );
    },
  );
}
