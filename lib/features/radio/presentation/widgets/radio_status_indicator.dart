import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';

/// Truthful status capsule inside the LCD glass. The green illuminated
/// dot and «بث مباشر» appear ONLY on confirmed playing+ready; every other
/// state gets its own restrained dot colour and label. No pulsing.
class RadioStatusIndicator extends StatelessWidget {
  const RadioStatusIndicator({
    required this.state,
    required this.tokens,
    super.key,
  });

  final RadioPlaybackState state;
  final RadioVisualTokens tokens;

  @override
  Widget build(BuildContext context) {
    final (label, dot, live) = switch (state.status) {
      RadioPlaybackStatus.playing => ('بث مباشر', tokens.liveDot, true),
      RadioPlaybackStatus.connecting => (
        'جارٍ الاتصال',
        const Color(0xFFE3C88D),
        false,
      ),
      RadioPlaybackStatus.buffering => (
        'جارٍ التحميل',
        const Color(0xFFE3C88D),
        false,
      ),
      RadioPlaybackStatus.reconnecting => (
        'إعادة الاتصال',
        const Color(0xFFE3C88D),
        false,
      ),
      RadioPlaybackStatus.paused => (
        'إيقاف مؤقت',
        const Color(0xFFF0DDB6),
        false,
      ),
      RadioPlaybackStatus.error => ('خطأ', const Color(0xFFD98A5A), false),
      RadioPlaybackStatus.idle => ('جاهز', const Color(0xFFC9D8B4), false),
      RadioPlaybackStatus.stopped => ('متوقف', const Color(0xFFC9D8B4), false),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: live
              ? tokens.liveDot.withValues(alpha: .45)
              : Colors.white.withValues(alpha: .16),
        ),
        color: live
            ? tokens.liveCapsule.withValues(alpha: .88)
            : Colors.black.withValues(alpha: .30),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .35),
            blurRadius: 3,
            offset: const Offset(0, 1.5),
            blurStyle: BlurStyle.inner,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dot,
              boxShadow: [
                BoxShadow(
                  color: dot.withValues(alpha: live ? .65 : .35),
                  blurRadius: live ? 6 : 3,
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: live ? const Color(0xFFFFF3DA) : tokens.lcdText,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
