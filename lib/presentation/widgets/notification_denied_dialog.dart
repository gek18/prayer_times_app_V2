import 'package:flutter/material.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';

Future<void> showNotificationDeniedDialog(
  BuildContext context,
  Future<bool> Function() openSettings,
) async {
  final open = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final l10n = AppLocalizations.of(dialogContext);
      return AlertDialog(
        scrollable: true,
        title: Text(l10n.settingsNotificationsDisabled),
        content: Text(l10n.settingsPermissionsNotificationsBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.settingsPermissionLater),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.settingsNotificationSettingsAction),
          ),
        ],
      );
    },
  );
  if (open == true) await openSettings();
}
