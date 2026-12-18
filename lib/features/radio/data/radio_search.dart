import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';

/// Pure local search over radio stations.
///
/// Normalization is applied only to the matched copy of the text; the
/// original displayed text is never changed. No remote search is ever
/// performed.
abstract final class RadioSearch {
  static final RegExp _combiningMarks = RegExp(
    '[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]',
  );

  /// أ إ آ ٱ folded to ا.
  static final RegExp _alefVariants = RegExp('[\u0622\u0623\u0625\u0671]');

  /// Decorative punctuation in provider names is treated as a separator,
  /// mirroring the existing Quran search normalizer.
  static final RegExp _nonLettersOrNumbers = RegExp(
    r'[^\p{L}\p{N}]+',
    unicode: true,
  );

  static final RegExp _whitespace = RegExp(r'\s+');

  /// Normalizes query and candidate text:
  ///
  /// * trims surrounding whitespace,
  /// * lowercases Latin characters,
  /// * removes Arabic diacritics and tatweel,
  /// * folds أ, إ, آ, ٱ to ا and ى to ي,
  /// * collapses repeated whitespace.
  static String normalize(String input) => input
      .trim()
      .toLowerCase()
      .replaceAll(_combiningMarks, '')
      .replaceAll('\u0640', '')
      .replaceAll(_alefVariants, '\u0627')
      .replaceAll('\u0649', '\u064A')
      .replaceAll(_nonLettersOrNumbers, ' ')
      .replaceAll(_whitespace, ' ')
      .trim();

  /// Splits a query into whitespace-separated normalized terms.
  static List<String> terms(String query) {
    final normalized = normalize(query);
    if (normalized.isEmpty) return const [];
    return List.unmodifiable(normalized.split(' '));
  }

  /// Searches [stations] (callers pass the eligible view) for [query],
  /// applying optional [category], [reciterCode], and [riwayahCode]
  /// filters.
  ///
  /// An empty query returns every station that matches the active filters.
  /// Multiple whitespace-separated query terms use AND matching: every
  /// term must be contained in the station's normalized searchable text.
  /// Results preserve the input catalog order.
  static List<RadioStation> search({
    required List<RadioStation> stations,
    required String query,
    RadioCategory? category,
    String? reciterCode,
    String? riwayahCode,
  }) {
    final queryTerms = terms(query);
    final reciterFilter = _normalizedCode(reciterCode);
    final riwayahFilter = _normalizedCode(riwayahCode);
    final matches = stations.where((station) {
      if (category != null && station.category != category) {
        return false;
      }
      if (reciterFilter != null &&
          _normalizedCode(station.reciterCode) != reciterFilter) {
        return false;
      }
      if (riwayahFilter != null &&
          _normalizedCode(station.riwayahCode) != riwayahFilter) {
        return false;
      }
      if (queryTerms.isEmpty) return true;
      final haystack = normalize(
        [
          station.name,
          station.reciterName ?? '',
          station.reciterCode ?? '',
          station.category.arabicLabel,
          station.riwayahName ?? '',
          station.riwayahCode ?? '',
        ].join(' '),
      );
      return queryTerms.every((term) => haystack.contains(term));
    }).toList();
    return List.unmodifiable(matches);
  }

  static String? _normalizedCode(String? code) {
    final trimmed = code?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    return normalize(trimmed);
  }
}
