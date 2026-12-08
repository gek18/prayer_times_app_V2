import 'package:flutter/material.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/settings/settings_widgets.dart';
import 'package:url_launcher/url_launcher.dart';

class AudioCreditsPage extends StatelessWidget {
  const AudioCreditsPage({super.key});

  static const _commons =
      'https://commons.wikimedia.org/wiki/File:33937_ejaz215_call-to-prayer-from-the-prophet-s-mo.ogg';
  static const _ccBy = 'https://creativecommons.org/licenses/by/3.0/';
  static const _islamHouse = 'https://islamhouse.com/ar/audios/808260/';
  static const _islamHousePolicy =
      'https://github.com/IslamHouse-API/multilingual-quran-hadith-islamic-content-database-api-hub';
  static const _pixabay =
      'https://pixabay.com/sound-effects/film-special-effects-notification-sound-type-20-no-copyright-410276/';
  static const _pixabayTerms = 'https://pixabay.com/service/terms/';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.salatTokens;
    return SettingsScaffold(title: l.audioCreditsTitle, children: [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: t.space4),
        child: Text(l.audioCreditsIntro, style: t.bodySmall),
      ),
      SizedBox(height: t.space3),
      _AudioCredit(
        title: l.audioCreditMadinahTitle,
        details: l.audioCreditMadinahDetails,
        sourceLabel: l.audioCreditSource,
        sourceUrl: _commons,
        licenseLabel: l.audioCreditCcBy,
        licenseUrl: _ccBy,
      ),
      for (var i = 0; i < 4; i++)
        _AudioCredit(
          title: [
            l.audioCreditBasrawiTitle,
            l.audioCreditKhawajTitle,
            l.audioCreditAbdulazizTitle,
            l.audioCreditAbdullahTitle,
          ][i],
          details: [
            l.audioCreditBasrawiDetails,
            l.audioCreditKhawajDetails,
            l.audioCreditAbdulazizDetails,
            l.audioCreditAbdullahDetails,
          ][i],
          sourceLabel: l.audioCreditSource,
          sourceUrl: _islamHouse,
          licenseLabel: l.audioCreditIslamHousePolicy,
          licenseUrl: _islamHousePolicy,
        ),
      _AudioCredit(
        title: l.audioCreditNotificationTitle,
        details: l.audioCreditNotificationDetails,
        sourceLabel: l.audioCreditSource,
        sourceUrl: _pixabay,
        licenseLabel: l.audioCreditPixabayTerms,
        licenseUrl: _pixabayTerms,
      ),
      SizedBox(height: t.space4),
    ]);
  }
}

class _AudioCredit extends StatelessWidget {
  const _AudioCredit({
    required this.title,
    required this.details,
    required this.sourceLabel,
    required this.sourceUrl,
    required this.licenseLabel,
    required this.licenseUrl,
  });

  final String title;
  final String details;
  final String sourceLabel;
  final String sourceUrl;
  final String licenseLabel;
  final String licenseUrl;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.salatTokens;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: t.space4, vertical: t.space2),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: t.palette.surface,
            borderRadius: BorderRadius.circular(t.radiusControl),
            border: Border.all(color: t.palette.line),
          ),
          child: Padding(
            padding: EdgeInsets.all(t.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.actionLabel),
                SizedBox(height: t.space2),
                Text(details, style: t.bodySmall),
                SizedBox(height: t.space2),
                _CreditLink(label: sourceLabel, url: sourceUrl),
                _CreditLink(label: licenseLabel, url: licenseUrl),
                SizedBox(height: t.space2),
                Text(l.audioCreditRightsNote, style: t.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CreditLink extends StatelessWidget {
  const _CreditLink({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () async {
              final uri = Uri.parse(url);
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            },
            icon: const Icon(Icons.open_in_new),
            label: Text(label),
          ),
        ),
      ),
    );
  }
}
