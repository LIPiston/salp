import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../l10n/localization.dart';
import 'alert_settings.dart';
import 'host.dart';
import 'repository.dart';

typedef DesktopAlertTransport = Future<void> Function(
  String title,
  String message,
);
typedef WebhookAlertTransport = Future<void> Function(
  Uri uri,
  Map<String, Object> payload,
);

/// One instance per repository serializes deliveries and cooldown checks.
/// Transports are injectable; tests never need an OS notifier or HTTP server.
class ServerAlertService {
  ServerAlertService(
    this.repository, {
    DesktopAlertTransport? desktop,
    WebhookAlertTransport? webhook,
    DateTime Function()? now,
  }) : _desktop = desktop ?? sendDesktopAlert,
       _webhook = webhook ?? sendAlertWebhook,
       _now = now ?? DateTime.now;

  final Repository repository;
  final DesktopAlertTransport _desktop;
  final WebhookAlertTransport _webhook;
  final DateTime Function() _now;
  Future<void> _queue = Future.value();

  Future<void> notify(Host host, String message) {
    final authority = repository.epoch;
    final next = _queue.then((_) => _deliver(host, message, authority));
    _queue = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<void> _deliver(Host host, String message, int authority) async {
    if (repository.locked || authority != repository.epoch) return;
    final settings = repository.alertSettings;
    if (!settings.hostIds.contains(host.id) ||
        !repository.hosts.any((entry) => entry.id == host.id) ||
        (!settings.desktop && !settings.webhook) ||
        message.trim().isEmpty) {
      return;
    }
    final now = _now().toUtc();
    if (repository.alertHistory.any(
      (record) =>
          record.hostId == host.id &&
          now.difference(record.time).inSeconds < settings.cooldownSeconds,
    )) {
      return;
    }
    final record = AlertRecord(
      id: Host.newId(),
      hostId: host.id,
      hostLabel: host.label,
      message: message.trim().substring(
        0,
        message.trim().length.clamp(0, 2000),
      ),
      time: now,
      desktop: settings.desktop
          ? AlertDelivery.pending
          : AlertDelivery.disabled,
      webhook: settings.webhook
          ? AlertDelivery.pending
          : AlertDelivery.disabled,
    );
    await repository.update((draft) {
      draft.alertHistory.insert(0, record);
      if (draft.alertHistory.length > 100) {
        draft.alertHistory.removeRange(100, draft.alertHistory.length);
      }
    }, authority: authority);

    Future<AlertDelivery> deliver(
      bool enabled,
      bool Function(AlertSettings current) stillEnabled,
      Future<void> Function() send,
    ) async {
      if (!enabled) return AlertDelivery.disabled;
      try {
        repository.checkAuthority(authority);
        final current = repository.alertSettings;
        if (!current.hostIds.contains(host.id) ||
            !repository.hosts.any((entry) => entry.id == host.id) ||
            !stillEnabled(current)) {
          return AlertDelivery.disabled;
        }
        await send();
        return AlertDelivery.sent;
      } catch (_) {
        // Do not persist transport exceptions: URLs may contain access tokens.
        return AlertDelivery.failed;
      }
    }

    final desktop = await deliver(
      settings.desktop,
      (current) => current.desktop,
      () => _desktop(host.label, record.message),
    );
    final webhook = await deliver(
      settings.webhook,
      (current) => current.webhook && current.webhookUrl == settings.webhookUrl,
      () async {
        final uri = AlertSettings.webhookUri(settings.webhookUrl);
        if (uri == null) throw const FormatException('Invalid webhook');
        await _webhook(uri, {
          'event': 'server.threshold',
          'hostId': host.id,
          'host': host.label,
          'message': record.message,
          'timestamp': now.toIso8601String(),
        });
      },
    );
    if (repository.locked || repository.epoch != authority) return;
    await repository.update((draft) {
      final index = draft.alertHistory.indexWhere(
        (entry) => entry.id == record.id,
      );
      if (index >= 0) {
        draft.alertHistory[index] = record.completed(desktop, webhook);
      }
    }, authority: authority);
  }
}

final _services = Expando<ServerAlertService>();
ServerAlertService serverAlertsFor(Repository repository) =>
    _services[repository] ??= ServerAlertService(repository);

/// Native desktop notifications without shell interpolation or extra plugins.
/// Missing notifier executables / denied OS permission become delivery failures.
Future<void> sendDesktopAlert(String title, String message) async {
  late final String executable;
  late final List<String> arguments;
  if (Platform.isLinux) {
    executable = 'notify-send';
    // notify-send bodies may interpret markup; escape it before passing it on.
    final escaped = const HtmlEscape().convert(message);
    arguments = [
      '--app-name=Salp',
      '--',
      const HtmlEscape().convert(title),
      escaped,
    ];
  } else if (Platform.isMacOS) {
    executable = 'osascript';
    arguments = [
      '-e',
      'on run argv\ndisplay notification (item 2 of argv) with title (item 1 of argv)\nend run',
      title,
      message,
    ];
  } else if (Platform.isWindows) {
    executable = 'powershell.exe';
    final xml =
        '<toast><visual><binding template="ToastGeneric"><text>${const HtmlEscape().convert(title)}</text><text>${const HtmlEscape().convert(message)}</text></binding></visual></toast>';
    final encodedXml = base64.encode(utf8.encode(xml));
    final script =
        '''[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] > \$null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] > \$null
\$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
\$xml.LoadXml([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$encodedXml')))
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('Salp').Show([Windows.UI.Notifications.ToastNotification]::new(\$xml))''';
    final bytes = <int>[
      for (final unit in script.codeUnits) ...[unit & 255, unit >> 8],
    ];
    arguments = [
      '-NoProfile',
      '-NonInteractive',
      '-EncodedCommand',
      base64.encode(bytes),
    ];
  } else {
    throw UnsupportedError('Desktop notifications unavailable');
  }
  final process = await Process.start(executable, arguments);
  // Drain output without retaining potentially sensitive OS error text.
  unawaited(process.stdout.drain<void>());
  unawaited(process.stderr.drain<void>());
  final exit = await process.exitCode.timeout(
    const Duration(seconds: 10),
    onTimeout: () {
      process.kill();
      throw TimeoutException('Desktop notification timeout');
    },
  );
  if (exit != 0) {
    throw const ProcessException('notification', [], 'Delivery failed');
  }
}

Future<void> sendAlertWebhook(Uri uri, Map<String, Object> payload) async {
  if (AlertSettings.webhookUri(uri.toString()) == null) {
    throw LocalizedFormatException((l10n) => l10n.alertsInvalidWebhook);
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    await (() async {
      final request = await client.postUrl(uri);
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(payload));
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const HttpException('Webhook delivery failed');
      }
      await response.drain<void>();
    })().timeout(const Duration(seconds: 10));
  } finally {
    client.close(force: true);
  }
}
