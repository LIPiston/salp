import 'package:flutter/foundation.dart';

enum BackgroundScope { workspace, terminal, both }

enum BackgroundFit { cover, contain, tile }

@immutable
class BackgroundSettings {
  const BackgroundSettings({
    this.file,
    this.url,
    this.opacity = .2,
    this.blur = 8,
    this.scope = BackgroundScope.both,
    this.fit = BackgroundFit.cover,
  });
  final String? file, url;
  final double opacity, blur;
  final BackgroundScope scope;
  final BackgroundFit fit;
  bool get enabled => file != null;
  bool applies(bool terminal) =>
      enabled &&
      (scope == BackgroundScope.both ||
          scope ==
              (terminal
                  ? BackgroundScope.terminal
                  : BackgroundScope.workspace));
  BackgroundSettings copyWith({
    double? opacity,
    double? blur,
    BackgroundScope? scope,
    BackgroundFit? fit,
  }) => BackgroundSettings(
    file: file,
    url: url,
    opacity: opacity ?? this.opacity,
    blur: blur ?? this.blur,
    scope: scope ?? this.scope,
    fit: fit ?? this.fit,
  );
  factory BackgroundSettings.fromJson(Object? value) {
    if (value is! Map) return const BackgroundSettings();
    final file = value['file'];
    double number(String key, double fallback, double max) =>
        value[key] is num && (value[key] as num).isFinite
        ? (value[key] as num).toDouble().clamp(0, max)
        : fallback;
    return BackgroundSettings(
      file: file is String && RegExp(r'^[a-zA-Z0-9_-]+\.image$').hasMatch(file)
          ? file
          : null,
      url: value['url'] is String ? value['url'] as String : null,
      opacity: number('opacity', .2, 1),
      blur: number('blur', 8, 24),
      scope:
          BackgroundScope.values
              .where((s) => s.name == value['scope'])
              .firstOrNull ??
          BackgroundScope.both,
      fit:
          BackgroundFit.values
              .where((s) => s.name == value['fit'])
              .firstOrNull ??
          BackgroundFit.cover,
    );
  }
  Map<String, dynamic> toJson() => {
    'file': file,
    'url': url,
    'opacity': opacity,
    'blur': blur,
    'scope': scope.name,
    'fit': fit.name,
  };
  @override
  bool operator ==(Object other) =>
      other is BackgroundSettings &&
      file == other.file &&
      url == other.url &&
      opacity == other.opacity &&
      blur == other.blur &&
      scope == other.scope &&
      fit == other.fit;
  @override
  int get hashCode => Object.hash(file, url, opacity, blur, scope, fit);
}
