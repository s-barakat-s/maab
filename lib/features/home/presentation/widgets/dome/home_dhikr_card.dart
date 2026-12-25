import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/arabic_text.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_parts.dart'
    show dhikrSpan;
import 'package:tasbeh/features/home/data/repositories/daily_dhikr_repository.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_card.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_style.dart';

/// «ذكر اليوم»: every touch counts one and passes one bead of the strand.
class HomeDhikrCard extends StatefulWidget {
  const HomeDhikrCard({super.key});

  @override
  State<HomeDhikrCard> createState() => _HomeDhikrCardState();
}

class _HomeDhikrCardState extends State<HomeDhikrCard> {
  final _repository = DailyDhikrRepository.instance;
  late (String?, int) _counted;
  int _passed = 0;

  @override
  void initState() {
    super.initState();
    _counted = _state;
    _repository
      ..addListener(_onChanged)
      ..initialize();
  }

  @override
  void dispose() {
    _repository.removeListener(_onChanged);
    super.dispose();
  }

  (String?, int) get _state =>
      (_repository.currentDhikr?.id, _repository.remainingCount);

  void _onChanged() {
    if (!mounted) return;
    final before = _counted;
    setState(() {
      _counted = _state;
      // A bead passes only for a count that was really taken.
      if (before.$1 != null && before != _counted) _passed++;
    });
  }

  /// Longer texts are set smaller, and are always shown whole.
  static double _sizeFor(String text) => switch (text.length) {
    <= 26 => 31,
    <= 60 => 25,
    _ => 21,
  };

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    final dhikr = _repository.currentDhikr;
    final left = _repository.remainingCount;
    return HomeCard(
      onTap: dhikr == null ? null : _repository.decrement,
      semanticLabel: dhikr == null
          ? 'ذكر اليوم'
          : 'ذكر اليوم، ${dhikr.text}، ${ArabicText.times(left)}',
      child: Column(
        children: [
          const SizedBox(height: 18),
          Text('ذكر اليوم', style: style.sans(14, color: style.faint)),
          AnimatedSize(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeInOutCubic,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 420),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: dhikr == null
                  ? const SizedBox(height: 62, width: double.infinity)
                  : Padding(
                      key: ValueKey(dhikr.id),
                      padding: const EdgeInsets.fromLTRB(26, 4, 26, 2),
                      child: SizedBox(
                        width: double.infinity,
                        child: Text.rich(
                          dhikrSpan(
                            dhikr.text,
                            size: _sizeFor(dhikr.text),
                            color: style.text,
                          ),
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                        ),
                      ),
                    ),
            ),
          ),
          Text(
            dhikr == null ? '' : ArabicText.times(left),
            style: style.sans(14, color: style.faint),
          ),
          const SizedBox(height: 14),
          ExcludeSemantics(
            child: RepaintBoundary(
              child: SizedBox(
                height: 74,
                width: double.infinity,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: _passed.toDouble()),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  builder: (context, passed, _) => _Strand(shift: passed % 1),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The top of a large strand. [shift] moves it by a part of one bead.
class _Strand extends StatelessWidget {
  const _Strand({required this.shift});

  final double shift;

  static const _bead = 51.0;
  static const _radius = 250.0;
  static const _step = 11.6 * math.pi / 180;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final middle = constraints.maxWidth / 2;
      final side = ((middle + _bead) / (_radius * _step)).ceil();
      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = -side; i <= side; i++)
            Positioned(
              left:
                  middle + _radius * math.sin((i + shift) * _step) - _bead / 2,
              top: _radius * (1 - math.cos((i + shift) * _step)),
              width: _bead,
              height: _bead,
              child: Image.asset(
                'assets/tasbeeh/bead_emerald.png',
                cacheWidth: 160,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
              ),
            ),
        ],
      );
    },
  );
}
