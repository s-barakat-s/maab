import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';

import 'khatmah_controls.dart';
import 'khatmah_desk.dart';
import 'khatmah_names.dart';
import 'khatmah_page.dart';
import 'khatmah_plan.dart';
import 'khatmah_sheet.dart';
import 'khatmah_sky.dart';
import 'khatmah_style.dart';

/// The khatmah inside the Quran's tabs: its horizon in a card that opens the
/// whole page, and the finished khatmahs under it.
class KhatmahTab extends StatefulWidget {
  const KhatmahTab({required this.desk, required this.activation, super.key});

  final KhatmahDesk desk;

  /// A changed value asks for exactly one silent reload.
  final int activation;

  @override
  State<KhatmahTab> createState() => _KhatmahTabState();
}

class _KhatmahTabState extends State<KhatmahTab>
    with SingleTickerProviderStateMixin, KhatmahShader {
  late final _light = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  KhatmahData? _data;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    loadShader();
    unawaited(
      KhatmahNames.load().then((_) {
        if (mounted) setState(() {});
      }),
    );
    unawaited(_reload());
  }

  @override
  void didUpdateWidget(KhatmahTab old) {
    super.didUpdateWidget(old);
    if (old.activation != widget.activation) unawaited(_reload());
  }

  @override
  void dispose() {
    _light.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    if (_failed) setState(() => _failed = false);
    try {
      final data = await widget.desk.load();
      if (!mounted) return;
      setState(() => _data = data);
      if (MediaQuery.disableAnimationsOf(context)) {
        _light.value = 1;
      } else {
        unawaited(_light.forward());
      }
    } on Object {
      if (mounted && _data == null) setState(() => _failed = true);
    }
  }

  Future<void> _open() async {
    await Navigator.of(context).push<void>(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (_, _, _) => Directionality(
          textDirection: TextDirection.rtl,
          child: KhatmahPage(desk: widget.desk, initial: _data),
        ),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
    if (mounted) await _reload();
  }

  Future<void> _continue(int page) async {
    await widget.desk.openPage(page);
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final style = KhatmahStyle.of(context);
    final data = _data;
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'تعذر تحميل بيانات الختمة',
                textAlign: TextAlign.center,
                style: style.serif(21),
              ),
              const SizedBox(height: 20),
              KhatmahButton(
                label: 'إعادة المحاولة',
                unit: 1,
                onTap: () => unawaited(_reload()),
              ),
            ],
          ),
        ),
      );
    }
    if (data == null) return const SizedBox.expand();
    final (active, history, _) = data;
    return ListView(
      key: const PageStorageKey<String>('quran-khatmah-scroll'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: FadeTransition(
              opacity: CurvedAnimation(
                parent: _light,
                curve: const Interval(0, .4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _card(style, active),
                  if (history.isNotEmpty) ...[
                    const SizedBox(height: 30),
                    Text('الختمات المكتملة', style: style.serif(21)),
                    KhatmahHistory(history: history),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(KhatmahStyle style, QuranKhatmah? active) {
    const radius = BorderRadius.all(Radius.circular(36));
    final page = active == null
        ? 0
        : math.min(active.readUpTo + 1, KhatmahMushaf.pages);
    final today = DateTime.now();
    final finish = active == null
        ? null
        : KhatmahPace.of(active, today)?.finish ?? active.targetDate;
    final rise = CurvedAnimation(parent: _light, curve: Curves.easeInOutCubic);
    const apex = 176.0;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.25,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          color: style.ground,
          border: Border.all(color: style.line),
          boxShadow: style.dark
              ? const []
              : const [
                  BoxShadow(
                    color: Color.fromRGBO(18, 66, 48, .26),
                    blurRadius: 34,
                    spreadRadius: -18,
                    offset: Offset(0, 18),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: SizedBox(
            height: 350,
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: KhatmahSkyPainter(
                        scene: () => KhatmahScene(
                          apex: apex,
                          unit: .86,
                          read: active == null
                              ? 0
                              : rise.value *
                                    active.readUpTo /
                                    KhatmahMushaf.pages,
                          arc: active == null ? 0 : 1,
                          rest: active == null ? 1 : 0,
                          light: _light.value,
                        ),
                        style: style,
                        shader: shader,
                        pixels: MediaQuery.devicePixelRatioOf(context),
                        repaint: _light,
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: () => unawaited(_open()),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
                        child: Column(
                          children: [
                            SizedBox(
                              height: apex - 14,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 18),
                                child: active == null
                                    ? _fit(
                                        'ختمة جديدة',
                                        style.serif(42, color: style.sky),
                                      )
                                    : Column(
                                        children: [
                                          SizedBox(
                                            height: 26,
                                            child: _fit(
                                              'وصلت إلى صفحة',
                                              style.sans(
                                                15.5,
                                                color: style.sky.withValues(
                                                  alpha: .9,
                                                ),
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: _fit(
                                              '$page',
                                              style
                                                  .number(104, color: style.sky)
                                                  .copyWith(height: 1),
                                              scales: false,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                        ],
                                      ),
                              ),
                            ),
                            const SizedBox(height: 28),
                            SizedBox(
                              height: 44,
                              child: _fit(
                                active == null
                                    ? 'صفحاتك في اليوم'
                                    : KhatmahNames.surah(
                                        KhatmahMushaf.surahOfPage(page),
                                      ),
                                style.serif(29),
                              ),
                            ),
                            SizedBox(
                              height: 26,
                              child: _fit(
                                active == null
                                    ? 'اختر عددها، واعرف متى تختم'
                                    : finish == null
                                    ? 'باقي ${KhatmahWords.pages(active.remainingPages)}'
                                    : 'تختم في ${KhatmahWords.date(finish, today)}',
                                style.sans(14.5, color: style.soft),
                              ),
                            ),
                            const Spacer(),
                            KhatmahButton(
                              label: active == null ? 'ابدأ' : 'أكمل القراءة',
                              unit: .93,
                              onTap: () => unawaited(
                                active == null ? _open() : _continue(page),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _fit(String text, TextStyle style, {bool scales = true}) =>
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          textScaler: scales ? null : TextScaler.noScaling,
          style: style,
        ),
      );
}
