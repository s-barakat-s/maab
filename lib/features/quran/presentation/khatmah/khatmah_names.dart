import 'dart:convert';

import 'package:flutter/services.dart';

/// The surah names the reader itself uses, read once.
abstract final class KhatmahNames {
  static const _asset = 'assets/data/quran/qpc_v4_surah_metadata.json';
  static List<String> _names = const [];
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final json = jsonDecode(await rootBundle.loadString(_asset));
    _names = List<String>.from(
      (json as Map<String, dynamic>)['names_arabic'] as List,
    );
  }

  /// «سورة الكهف»; empty for the moment before the names arrive.
  static String surah(int number) =>
      _names.length < number ? '' : 'سورة ${_names[number - 1]}';
}
