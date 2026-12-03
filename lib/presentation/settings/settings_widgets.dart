import 'package:flutter/material.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';
import 'package:prayer_times_app/presentation/widgets/salat_pressable.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_background.dart';

class SettingsScaffold extends StatelessWidget {
  const SettingsScaffold(
      {required this.title, required this.children, super.key});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final t = context.salatTokens;
    return Scaffold(
        backgroundColor: t.palette.background,
        body: Stack(children: [
          const SolarHomeBackground(),
          SafeArea(
              child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                        padding: EdgeInsetsDirectional.fromSTEB(
                            t.space5, t.space4, t.space5, t.space8),
                        child: Center(
                            child: ConstrainedBox(
                                constraints: BoxConstraints(
                                    maxWidth: constraints.maxWidth >= 700
                                        ? 760
                                        : t.contentMaxWidth),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      LocationFlowHeader(
                                          title: title,
                                          onBack: () =>
                                              Navigator.of(context).maybePop()),
                                      SizedBox(height: t.space5),
                                      ...children,
                                    ]))),
                      ))),
        ]));
  }
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({required this.title, required this.children, super.key});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final t = context.salatTokens;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
          padding:
              EdgeInsetsDirectional.only(start: t.space2, bottom: t.space2),
          child: Semantics(
              header: true, child: Text(title, style: t.sectionTitle))),
      DecoratedBox(
          decoration: BoxDecoration(
              color: t.palette.surface,
              borderRadius: BorderRadius.circular(t.radiusHero),
              border: Border.all(color: t.palette.line)),
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Padding(
                    padding: EdgeInsets.symmetric(horizontal: t.space4),
                    child: Divider(height: 1, color: t.palette.line)),
              children[i],
            ]
          ])),
    ]);
  }
}

class SettingsRow extends StatelessWidget {
  const SettingsRow(
      {required this.title,
      required this.icon,
      required this.onTap,
      this.summary,
      this.selected,
      super.key});
  final String title;
  final String? summary;
  final IconData icon;
  final VoidCallback? onTap;
  final bool? selected;
  @override
  Widget build(BuildContext context) {
    final t = context.salatTokens;
    return MergeSemantics(
        child: Semantics(
            selected: selected,
            child: SalatPressable(
              label: summary == null ? title : '$title, $summary',
              onPressed: onTap,
              sortOrder: 0,
              child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: t.minimumHitTarget),
                  child: Padding(
                      padding: EdgeInsets.all(t.space4),
                      child: Row(children: [
                        Icon(icon,
                            size: t.iconRegular,
                            color: onTap == null
                                ? t.palette.textMuted
                                : t.palette.accentText),
                        SizedBox(width: t.space3),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(title, style: t.actionLabel),
                              if (summary != null) ...[
                                SizedBox(height: t.space1),
                                Text(summary!,
                                    style: t.bodySmall.copyWith(
                                        color: t.palette.textSecondary))
                              ],
                            ])),
                        if (selected == null) ...[
                          SizedBox(width: t.space2),
                          Icon(
                              Directionality.of(context) == TextDirection.rtl
                                  ? Icons.chevron_left
                                  : Icons.chevron_right,
                              color: t.palette.textMuted,
                              size: t.iconSmall)
                        ],
                      ]))),
            )));
  }
}

class SettingsReminder extends StatelessWidget {
  const SettingsReminder(
      {required this.value, required this.onChanged, super.key});
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) {
    final t = context.salatTokens;
    final l = AppLocalizations.of(context);
    return Padding(
        padding: EdgeInsets.all(t.space4),
        child: Row(children: [
          Icon(Icons.alarm, size: t.iconRegular, color: t.palette.accentText),
          SizedBox(width: t.space3),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(l.settingsPreFajr, style: t.actionLabel),
                SizedBox(height: t.space1),
                Text(l.settingsPreFajrDescription,
                    style:
                        t.bodySmall.copyWith(color: t.palette.textSecondary)),
              ])),
          Semantics(
              label: l.settingsPreFajr,
              child: Switch.adaptive(
                  key: const ValueKey('settings-reminder'),
                  value: value,
                  onChanged: onChanged,
                  activeTrackColor: t.palette.accent,
                  activeThumbColor: t.palette.accentContent)),
        ]));
  }
}

class SettingsChoicePage extends StatefulWidget {
  const SettingsChoicePage({
    required this.title,
    required this.options,
    required this.selectedIndex,
    required this.saveLabel,
    required this.cancelLabel,
    super.key,
  });

  final String title;
  final List<String> options;
  final int selectedIndex;
  final String saveLabel;
  final String cancelLabel;

  @override
  State<SettingsChoicePage> createState() => _SettingsChoicePageState();
}

class _SettingsChoicePageState extends State<SettingsChoicePage> {
  late int? _draftIndex =
      widget.selectedIndex >= 0 && widget.selectedIndex < widget.options.length
          ? widget.selectedIndex
          : null;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    return SettingsScaffold(
      title: widget.title,
      children: [
        SettingsGroup(
          title: widget.title,
          children: [
            for (var index = 0; index < widget.options.length; index++)
              SettingsRow(
                key: ValueKey('settings-choice-$index'),
                title: widget.options[index],
                icon: _draftIndex == index
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                selected: _draftIndex == index,
                onTap: () => setState(() => _draftIndex = index),
              ),
          ],
        ),
        SizedBox(height: tokens.space4),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('settings-choice-cancel'),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(widget.cancelLabel),
              ),
            ),
            SizedBox(width: tokens.space3),
            Expanded(
              child: FilledButton(
                key: const ValueKey('settings-choice-save'),
                onPressed: _draftIndex == null
                    ? null
                    : () => Navigator.of(context).pop(_draftIndex),
                child: Text(widget.saveLabel),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class SettingsOffsetsPage extends StatelessWidget {
  const SettingsOffsetsPage({required this.controllers, super.key});
  final Map<PrayerEvent, TextEditingController> controllers;
  @override
  Widget build(BuildContext context) {
    final t = context.salatTokens;
    final l = AppLocalizations.of(context);
    final labels = [
      l.prayerNameFajr,
      l.prayerNameSunrise,
      l.prayerNameDhuhr,
      l.prayerNameAsr,
      l.prayerNameMaghrib,
      l.prayerNameIsha
    ];
    return SettingsScaffold(title: l.settingsAdjustmentsTitle, children: [
      LocationFlowMessage(message: l.settingsOffsetsDraftHelp),
      SizedBox(height: t.space4),
      for (final event in PrayerEvent.values) ...[
        TextField(
            key: ValueKey('offset-${event.name}'),
            controller: controllers[event],
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            // Signed numbers retain their sign order in both writing directions.
            textDirection: TextDirection.ltr,
            textAlign: Directionality.of(context) == TextDirection.rtl
                ? TextAlign.right
                : TextAlign.left,
            style: t.body,
            decoration: InputDecoration(
                labelText: labels[event.index],
                labelStyle:
                    t.bodySmall.copyWith(color: t.palette.textSecondary),
                filled: true,
                fillColor: t.palette.surface,
                contentPadding: EdgeInsets.all(t.space4),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(t.radiusControl),
                    borderSide: BorderSide(color: t.palette.line)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(t.radiusControl),
                    borderSide: BorderSide(color: t.palette.line)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(t.radiusControl),
                    borderSide: BorderSide(color: t.palette.focus)))),
        SizedBox(height: t.space3),
      ],
      ConstrainedBox(
          constraints: BoxConstraints(minHeight: t.minimumHitTarget),
          child: LocationFlowAction(
              key: const ValueKey('settings-offsets-back'),
              label: l.back,
              semanticsLabel: l.back,
              icon: Icons.check,
              onPressed: () => Navigator.of(context).pop())),
    ]);
  }
}
