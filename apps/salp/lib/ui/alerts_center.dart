import 'package:material_ui/material_ui.dart';

import '../core/alert_settings.dart';
import '../core/host.dart';
import '../core/repository.dart';
import '../core/server_alerts.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

/// Entry point for the workbench or server status panel owner.
Future<void> showAlertsCenter(BuildContext context, Repository repository) =>
    showDialog<void>(
      context: context,
      builder: (_) => AlertsCenter(repository: repository),
    );

/// Called by threshold detection after a server crosses its configured limit.
Future<void> notifyServerAlert(
  Repository repository,
  Host host,
  String message,
) => serverAlertsFor(repository).notify(host, message);

class AlertsCenter extends StatefulWidget {
  const AlertsCenter({super.key, required this.repository});
  final Repository repository;

  @override
  State<AlertsCenter> createState() => _AlertsCenterState();
}

class _AlertsCenterState extends State<AlertsCenter> {
  late final int authority = widget.repository.epoch;
  late final hosts = {...widget.repository.alertSettings.hostIds};
  late bool desktop = widget.repository.alertSettings.desktop;
  late bool webhook = widget.repository.alertSettings.webhook;
  late int cooldown = widget.repository.alertSettings.cooldownSeconds;
  late final url = TextEditingController(
    text: widget.repository.alertSettings.webhookUrl,
  );
  bool busy = false;
  String? error;
  bool saved = false;

  @override
  void dispose() {
    url.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (webhook && AlertSettings.webhookUri(url.text) == null) {
      setState(() => error = context.l10n.alertsInvalidWebhook);
      return;
    }
    await change(
      () => widget.repository.update((draft) {
        draft.alertSettings = AlertSettings(
          hostIds: Set.unmodifiable(
            hosts.where((id) => draft.hosts.any((host) => host.id == id)),
          ),
          desktop: desktop,
          webhook: webhook,
          webhookUrl: url.text.trim(),
          cooldownSeconds: cooldown,
        );
      }, authority: authority),
    );
  }

  Future<void> change(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
      saved = false;
    });
    try {
      await action();
      if (mounted) setState(() => saved = true);
    } catch (_) {
      if (mounted) setState(() => error = context.l10n.alertsSaveFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String status(AlertDelivery value) => switch (value) {
    AlertDelivery.disabled => context.l10n.alertsDisabled,
    AlertDelivery.pending => context.l10n.alertsPending,
    AlertDelivery.sent => context.l10n.alertsSent,
    AlertDelivery.failed => context.l10n.alertsFailed,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return AlertDialog(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SalpTokens.radiusDialog),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      title: Text(l10n.alertsTitle),
      content: SizedBox(
        width: 680,
        child: ValueListenableBuilder<int>(
          valueListenable: widget.repository.revision,
          builder: (context, _, _) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.alertsIntro, style: theme.textTheme.bodyMedium),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.alertsDesktop),
                  subtitle: Text(l10n.alertsDesktopHelp),
                  value: desktop,
                  onChanged: busy
                      ? null
                      : (value) => setState(() {
                          desktop = value;
                          saved = false;
                        }),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.alertsWebhook),
                  subtitle: Text(l10n.alertsWebhookHelp),
                  value: webhook,
                  onChanged: busy
                      ? null
                      : (value) => setState(() {
                          webhook = value;
                          saved = false;
                        }),
                ),
                if (webhook)
                  Padding(
                    padding: const EdgeInsets.only(bottom: SalpTokens.space3),
                    child: TextField(
                      key: const Key('alerts-webhook-url'),
                      controller: url,
                      enabled: !busy,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      onChanged: (_) => setState(() => saved = false),
                      decoration: InputDecoration(
                        labelText: l10n.alertsWebhookUrl,
                      ),
                    ),
                  ),
                DropdownButtonFormField<int>(
                  initialValue: cooldown,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.alertsCooldown),
                  items: [
                    for (final seconds in {
                      0,
                      60,
                      300,
                      900,
                      cooldown,
                    }.toList()..sort())
                      DropdownMenuItem(
                        value: seconds,
                        child: Text(l10n.alertsSeconds(seconds)),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (value) => setState(() {
                          cooldown = value!;
                          saved = false;
                        }),
                ),
                const SizedBox(height: SalpTokens.space3),
                Text(l10n.alertsServers, style: theme.textTheme.titleSmall),
                if (widget.repository.hosts.isEmpty) Text(l10n.alertsNoServers),
                for (final host in widget.repository.hosts) ...[
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(host.label),
                    subtitle: Text(host.endpoint),
                    value: hosts.contains(host.id),
                    onChanged: busy
                        ? null
                        : (value) => setState(() {
                            value! ? hosts.add(host.id) : hosts.remove(host.id);
                            saved = false;
                          }),
                  ),
                  const Divider(height: 1),
                ],
                const SizedBox(height: SalpTokens.space3),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: SalpTokens.space2,
                  children: [
                    Text(l10n.alertsHistory, style: theme.textTheme.titleSmall),
                    TextButton.icon(
                      onPressed: busy || widget.repository.alertHistory.isEmpty
                          ? null
                          : () => change(
                              () => widget.repository.update(
                                (draft) => draft.alertHistory.clear(),
                                authority: authority,
                              ),
                            ),
                      icon: const Icon(Icons.delete_outline),
                      label: Text(l10n.alertsClearHistory),
                    ),
                  ],
                ),
                if (widget.repository.alertHistory.isEmpty)
                  Text(l10n.alertsEmptyHistory),
                for (final record in widget.repository.alertHistory) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: SalpTokens.space2,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          record.hostLabel,
                          style: theme.textTheme.titleSmall,
                        ),
                        Text(record.message),
                        Text(
                          MaterialLocalizations.of(context)
                              .formatFullDate(record.time.toLocal()),
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          MaterialLocalizations.of(context).formatTimeOfDay(
                            TimeOfDay.fromDateTime(record.time.toLocal()),
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          '${l10n.alertsDesktop}: ${status(record.desktop)}',
                        ),
                        Text(
                          '${l10n.alertsWebhook}: ${status(record.webhook)}',
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                ],
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                if (saved) Text(l10n.alertsSaved),
                if (busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l10n.alertsClose),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(l10n.alertsSave),
        ),
      ],
    );
  }
}
