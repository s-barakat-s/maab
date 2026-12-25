import 'package:flutter/material.dart';
import 'package:tasbeh/features/home/domain/quran_reading.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_card.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_style.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';

/// Resumes the last reading position, or starts from the first page.
class HomeQuranCard extends StatefulWidget {
  const HomeQuranCard({required this.onContinue, this.onStart, super.key});

  final Future<void> Function(QuranReadingPosition position) onContinue;
  final VoidCallback? onStart;

  @override
  State<HomeQuranCard> createState() => _HomeQuranCardState();
}

class _HomeQuranCardState extends State<HomeQuranCard> {
  // Kept while the app is open, so coming back to Home never shows the card
  // empty while the position is read again.
  static QuranReadingPosition? _last;
  static bool _known = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _last = await QuranReadingSource.load();
    } finally {
      _known = true;
      if (mounted) setState(() {});
    }
  }

  void _open() {
    final position = _last;
    if (position == null) {
      widget.onStart?.call();
    } else {
      widget.onContinue(position);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    final position = _last;
    final surah = position == null ? 1 : position.ayahKey?.surahNumber;
    final name = position?.surahName;
    final title = position == null ? 'ابدأ القراءة' : 'أكمل القراءة';
    final detail = position == null
        ? 'من بداية المصحف'
        : 'صفحة ${position.pageNumber}';
    return HomeCard(
      onTap: _open,
      semanticLabel: [title, if (name != null) 'سورة $name', detail].join('، '),
      child: AnimatedOpacity(
        opacity: _known ? 1 : 0,
        duration: const Duration(milliseconds: 260),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 22, 14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 84),
            child: Row(
              children: [
                if (surah != null) ...[
                  // The calligraphy of the surah name: one glyph per surah.
                  Text(
                    String.fromCharCode(0xe000 + surah),
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontFamily: 'MaabQpcSurahName',
                      fontSize: 50,
                      height: 1,
                      color: style.text,
                    ),
                  ),
                  const SizedBox(width: 16),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style.title(19),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style.sans(14, color: style.faint),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: style.primary,
                    ),
                    boxShadow: style.primaryShadow,
                  ),
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    textDirection: TextDirection.ltr,
                    size: 17,
                    color: style.onPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
