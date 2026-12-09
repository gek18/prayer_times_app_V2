import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';

class HisnPage extends StatefulWidget {
  const HisnPage({super.key, @visibleForTesting this.loadData});

  @visibleForTesting
  final Future<String> Function()? loadData;

  @override
  State<HisnPage> createState() => _HisnPageState();
}

class _HisnPageState extends State<HisnPage> {
  List<dynamic> _hisnData = [];
  bool _isLoading = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    loadHisnData();
  }

  Future<void> loadHisnData() async {
    if (_isLoading && !_hasError) return;
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    try {
      final jsonString = await (widget.loadData?.call() ??
          rootBundle.loadString('assets/hisn_al_muslim.json'));
      final decoded = json.decode(jsonString);
      if (decoded is! List) throw const FormatException('Expected a list');
      if (!mounted) return;
      setState(() {
        _hisnData = decoded;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _hasError = true;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Text(l10n.hisnTitle, style: tokens.pageTitle),
        backgroundColor: palette.background,
        foregroundColor: palette.text,
        centerTitle: true,
        elevation: 0,
        actions: [
          Padding(
            padding: EdgeInsetsDirectional.only(end: tokens.space4),
            child: Icon(
              Icons.book_outlined,
              color: palette.accentText,
              size: tokens.iconRegular,
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                // Retain the existing paper texture as faint decoration only.
                opacity: 0.06,
                child: Image.asset(
                  'assets/images/back.png',
                  repeat: ImageRepeat.repeat,
                  alignment: const Alignment(0, 0.7),
                  fit: BoxFit.none,
                ),
              ),
            ),
          ),
          if (_isLoading)
            Center(
              child: Semantics(
                label: l10n.hisnLoading,
                child: CircularProgressIndicator(
                  key: const ValueKey<String>('hisn-loading'),
                  color: palette.accentText,
                ),
              ),
            )
          else if (_hasError)
            _StatusMessage(
              key: const ValueKey<String>('hisn-error'),
              message: l10n.hisnLoadFailure,
            )
          else if (_hisnData.isEmpty)
            _StatusMessage(
              key: const ValueKey<String>('hisn-empty'),
              message: l10n.hisnEmpty,
            )
          else
            LayoutBuilder(
              builder: (context, constraints) => Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth >= 700
                        ? 760
                        : constraints.maxWidth,
                  ),
                  child: ListView.builder(
                    key: const ValueKey<String>('hisn-category-list'),
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.space4,
                      vertical: tokens.space3,
                    ),
                    itemCount: _hisnData.length + 1,
                    itemBuilder: (context, index) {
                      if (index == _hisnData.length) {
                        return Padding(
                          padding: EdgeInsets.all(tokens.space3),
                          // Tanzil's terms require a link to tanzil.net.
                          child: TextButton(
                            onPressed: () => launchUrl(
                              Uri.parse('https://tanzil.net'),
                              mode: LaunchMode.externalApplication,
                            ),
                            child: Text(
                              l10n.hisnSourceCredit,
                              textAlign: TextAlign.center,
                              style: tokens.actionLabel,
                            ),
                          ),
                        );
                      }
                      final section = _hisnData[index] as Map<String, dynamic>;
                      final azkar = section['azkar'] as List<dynamic>;
                      return Card(
                        key: ValueKey<String>('hisn-category-$index'),
                        color: palette.surface,
                        margin: EdgeInsets.symmetric(vertical: tokens.space2),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(tokens.radiusControl),
                          side: BorderSide(color: palette.outline),
                        ),
                        elevation: 0,
                        clipBehavior: Clip.antiAlias,
                        child: ExpansionTile(
                          key: PageStorageKey<String>('hisn-section-$index'),
                          collapsedIconColor: palette.accentText,
                          iconColor: palette.accentText,
                          tilePadding:
                              EdgeInsets.symmetric(horizontal: tokens.space4),
                          childrenPadding:
                              EdgeInsets.only(bottom: tokens.space2),
                          title: Text(
                            section['title'] as String,
                            style: tokens.actionLabel,
                          ),
                          children: [
                            for (var itemIndex = 0;
                                itemIndex < azkar.length;
                                itemIndex++)
                              _DhikrTile(
                                key: ValueKey<String>(
                                    'hisn-dhikr-$index-$itemIndex'),
                                text: (azkar[itemIndex]
                                    as Map<String, dynamic>)['text'] as String,
                                // An accompanying instruction (when or how to
                                // recite) is kept apart from the recited text.
                                note: (azkar[itemIndex]
                                    as Map<String, dynamic>)['note'] as String?,
                                instruction: (azkar[itemIndex]
                                        as Map<String, dynamic>)['instruction'] ==
                                    true,
                                // Source references stay in the asset for verification
                                // and are not shown with each remembrance.
                                repeatLabel: switch ((azkar[itemIndex]
                                    as Map<String, dynamic>)['repeat']) {
                                  final int repeat =>
                                    l10n.hisnRepeatCount(repeat),
                                  _ => '',
                                },
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DhikrTile extends StatelessWidget {
  const _DhikrTile({
    required this.text,
    required this.repeatLabel,
    this.note,
    this.instruction = false,
    super.key,
  });

  final String text;
  final String repeatLabel;
  final String? note;
  final bool instruction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final guidance = GoogleFonts.tajawal(
      fontSize: 15,
      color: tokens.palette.accentText,
      height: 1.5,
    );
    return ListTile(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (note case final note?)
            Text(note, textAlign: TextAlign.right, style: guidance),
          Text(
            text,
            textAlign: TextAlign.right,
            style: instruction
                ? guidance
                : GoogleFonts.tajawal(
                    fontSize: 17,
                    color: tokens.palette.text,
                    height: 1.6,
                  ),
          ),
        ],
      ),
      subtitle: repeatLabel.isEmpty
          ? null
          : Text(
              repeatLabel,
              textAlign: TextAlign.right,
              style: GoogleFonts.tajawal(
                fontSize: 15,
                color: tokens.palette.accentText,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }
}

class _StatusMessage extends StatelessWidget {
  const _StatusMessage({
    required this.message,
    super.key,
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(tokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.book_outlined,
                size: 44, color: tokens.palette.accentText),
            SizedBox(height: tokens.space3),
            Text(
              message,
              textAlign: TextAlign.center,
              style: tokens.body.copyWith(color: tokens.palette.text),
            ),
          ],
        ),
      ),
    );
  }
}
