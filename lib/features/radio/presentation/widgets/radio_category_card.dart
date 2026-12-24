import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_category_artwork.dart';

/// Editorial category cover: procedural artwork fills the card, the
/// Arabic title sits on the cover like a book spine, with a brass rule
/// and the station count in a corner chip.
class RadioCategoryCard extends StatelessWidget {
  const RadioCategoryCard({
    required this.category,
    required this.count,
    required this.onTap,
    this.featured = false,
    super.key,
  });

  final RadioCategory category;
  final int count;
  final VoidCallback onTap;

  /// Wide cover treatment for the leading category.
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final art = RadioCategoryArt.of(category);
    return Semantics(
      button: true,
      label: '${category.arabicLabel}، $count إذاعة',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: art.bottom,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: RadioCategoryArtwork(
            category: category,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.center,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0x59000000)],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.topEnd,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x33000000),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: art.ink.withValues(alpha: .45),
                          ),
                        ),
                        child: Text(
                          '$count إذاعة',
                          style: TextStyle(
                            fontFamily: AppFonts.ui,
                            color: art.ink,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 34,
                      height: 2.4,
                      decoration: BoxDecoration(
                        color: art.ink,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      category.arabicLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppFonts.primary,
                        color: const Color(0xFFF6F1E0),
                        fontSize: featured ? 27 : 20,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
