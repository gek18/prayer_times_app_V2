import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:prayer_times_app/core/config/external_links.dart';
import 'package:prayer_times_app/core/services/ads_consent_coordinator.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/settings/settings_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

class PrivacyPage extends ConsumerWidget {
  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.salatTokens;
    final l = AppLocalizations.of(context);
    return SettingsScaffold(title: l.privacyTitle, children: [
      SettingsGroup(title: l.privacyTitle, children: [
        _PrivacyText(icon: Icons.location_on_outlined, text: l.privacyLocation),
        _PrivacyText(icon: Icons.ads_click_outlined, text: l.privacyAds),
        _PrivacyText(
          icon: Icons.phone_android_outlined,
          text: l.privacyDiagnostics,
        ),
        if (ExternalLinks.privacyPolicy case final String url)
          SettingsRow(
            title: l.privacyPolicy,
            icon: Icons.open_in_new,
            onTap: () => _open(context, Uri.parse(url)),
          )
        else
          SettingsRow(
            title: l.privacyPolicy,
            summary: l.privacyPolicyPending,
            icon: Icons.info_outline,
            onTap: () => _openSupportFallback(context),
          ),
      ]),
      SizedBox(height: t.space5),
      FutureBuilder<bool>(
        future: ref.read(adsConsentCoordinatorProvider).start().then(
              (_) => ref
                  .read(adsConsentCoordinatorProvider)
                  .privacyOptionsAvailable,
            ),
        builder: (context, snapshot) {
          if (snapshot.data != true) return const SizedBox.shrink();
          return SettingsGroup(title: l.privacyOptions, children: [
            SettingsRow(
              title: l.privacyOptions,
              icon: Icons.tune,
              onTap: () =>
                  ref.read(adsConsentCoordinatorProvider).showPrivacyOptions(),
            ),
          ]);
        },
      ),
    ]);
  }

  Future<void> _open(BuildContext context, Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Show a recoverable contact path below when no external app is available.
    }
    if (!context.mounted) return;
    await _openSupportFallback(context);
  }

  Future<void> _openSupportFallback(BuildContext context) async {
    await showSupportEmailFallback(context);
  }
}

Future<void> showSupportEmailFallback(
  BuildContext context, {
  Future<void> Function(String email)? copyEmail,
}) async {
  if (!context.mounted) return;
  final l = AppLocalizations.of(context);
  final t = context.salatTokens;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: t.palette.surface,
      title: Text(l.supportTitle),
      content: Text('${l.supportEmailFallback}\n${ExternalLinks.supportEmail}'),
      actions: [
        TextButton(
          onPressed: () async {
            final copy = copyEmail ??
                (email) => Clipboard.setData(ClipboardData(text: email));
            await copy(ExternalLinks.supportEmail);
            if (!dialogContext.mounted) return;
            Navigator.of(dialogContext).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l.supportEmailCopied)),
            );
          },
          child: Text(l.supportCopyEmail),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l.settingsOkay),
        ),
      ],
    ),
  );
}

class _PrivacyText extends StatelessWidget {
  const _PrivacyText({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.salatTokens;
    return Padding(
      padding: EdgeInsets.all(t.space4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: t.palette.accentText, size: t.iconRegular),
          SizedBox(width: t.space3),
          Expanded(child: Text(text, style: t.body)),
        ],
      ),
    );
  }
}

typedef ExternalUrlLauncher = Future<bool> Function(Uri uri);

Future<bool> openSupportEmail({ExternalUrlLauncher? launch}) async {
  final uri = Uri(
    scheme: 'mailto',
    path: ExternalLinks.supportEmail,
    queryParameters: {'subject': 'Salat Time support'},
  );
  try {
    return await (launch ?? launchUrl)(uri);
  } catch (_) {
    return false;
  }
}
