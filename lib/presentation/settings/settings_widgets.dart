import 'dart:async';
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
                          Icon(Icons.chevron_right,
                              color: t.palette.textMuted, size: t.iconSmall)
                        ],
                      ]))),
            )));
  }
}

class SettingsReminder extends StatelessWidget {
  const SettingsReminder({
    required this.switchKey,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
    super.key,
  });
  final Key switchKey;
  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) {
    final t = context.salatTokens;
    return Padding(
        padding: EdgeInsets.all(t.space4),
        child: Row(children: [
          Icon(Icons.alarm, size: t.iconRegular, color: t.palette.accentText),
          SizedBox(width: t.space3),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title, style: t.actionLabel),
                SizedBox(height: t.space1),
                Text(description,
                    style:
                        t.bodySmall.copyWith(color: t.palette.textSecondary)),
              ])),
          Semantics(
              label: title,
              child: Switch.adaptive(
                  key: switchKey,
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
    this.onPreview,
    this.stopPreview,
    this.onConfirm,
    super.key,
  });

  final String title;
  final List<String> options;
  final int selectedIndex;
  final String saveLabel;
  final String cancelLabel;
  final void Function(int)? onPreview;
  final VoidCallback? stopPreview;
  final Future<bool> Function(int)? onConfirm;

  @override
  State<SettingsChoicePage> createState() => _SettingsChoicePageState();
}

class _SettingsChoicePageState extends State<SettingsChoicePage> {
  AppLifecycleListener? _lifecycle;
  bool _saving = false;
  bool _previewing = false;

  @override
  void initState() {
    super.initState();
    if (widget.stopPreview != null) {
      _lifecycle = AppLifecycleListener(onInactive: _stop, onHide: _stop);
    }
  }

  void _stop() {
    if (!_previewing) return;
    _previewing = false;
    widget.stopPreview?.call();
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _stop();
    super.dispose();
  }

  Future<void> _confirm() async {
    final index = _draftIndex;
    if (_saving || index == null) return;
    _stop();
    final confirm = widget.onConfirm;
    if (confirm != null) {
      setState(() => _saving = true);
      final saved = await confirm(index);
      if (!mounted) return;
      if (!saved) {
        setState(() => _saving = false);
        return;
      }
    }
    Navigator.of(context).pop(index);
  }

  late int? _draftIndex =
      widget.selectedIndex >= 0 && widget.selectedIndex < widget.options.length
          ? widget.selectedIndex
          : null;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    return PopScope<int>(
        canPop: !_saving,
        onPopInvokedWithResult: (popped, _) {
          if (popped) _stop();
        },
        child: SettingsScaffold(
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
                    onTap: _saving
                        ? null
                        : () {
                            if (_saving) return;
                            setState(() => _draftIndex = index);
                            _previewing = widget.onPreview != null;
                            widget.onPreview?.call(index);
                          },
                  ),
              ],
            ),
            SizedBox(height: tokens.space4),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('settings-choice-cancel'),
                    onPressed:
                        _saving ? null : () => Navigator.of(context).maybePop(),
                    child: Text(widget.cancelLabel),
                  ),
                ),
                SizedBox(width: tokens.space3),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('settings-choice-save'),
                    onPressed: _draftIndex == null || _saving
                        ? null
                        : () => unawaited(_confirm()),
                    child: Text(widget.saveLabel),
                  ),
                ),
              ],
            ),
          ],
        ));
  }
}

class SettingsOffsetsPage extends StatefulWidget {
  const SettingsOffsetsPage(
      {required this.initial, required this.onSave, super.key});
  final Map<PrayerEvent, int> initial;
  final Future<bool> Function(Map<PrayerEvent, int>) onSave;

  @override
  State<SettingsOffsetsPage> createState() => _SettingsOffsetsPageState();
}

class _SettingsOffsetsPageState extends State<SettingsOffsetsPage> {
  late final controllers = {
    for (final event in PrayerEvent.values)
      event:
          TextEditingController(text: widget.initial[event]?.toString() ?? ''),
  };
  bool _saving = false;

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final values = <PrayerEvent, int>{};
    for (final entry in controllers.entries) {
      final text = entry.value.text.trim();
      if (text.isEmpty) continue;
      final value = int.tryParse(text);
      if (value == null || value.abs() > 180) {
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(SnackBar(
              content:
                  Text(AppLocalizations.of(context).settingsOffsetValidation)));
        return;
      }
      values[entry.key] = value;
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final saved = await widget.onSave(Map.unmodifiable(values));
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      setState(() => _saving = false);
    }
  }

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
    return PopScope<void>(
        canPop: !_saving,
        child: SettingsScaffold(title: l.settingsAdjustmentsTitle, children: [
          LocationFlowMessage(message: l.settingsOffsetsDraftHelp),
          SizedBox(height: t.space4),
          for (final event in PrayerEvent.values) ...[
            TextField(
                key: ValueKey('offset-${event.name}'),
                controller: controllers[event],
                readOnly: _saving,
                keyboardType:
                    const TextInputType.numberWithOptions(signed: true),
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
                  key: const ValueKey('settings-offsets-save'),
                  label: l.settingsSave,
                  semanticsLabel: l.settingsSave,
                  icon: Icons.check,
                  emphasized: true,
                  onPressed: _saving ? null : _save)),
        ]));
  }
}
