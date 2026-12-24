import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/adhkar_page_data.dart';

class DuaCatalog {
  const DuaCatalog({this.sections = const [], this.duas = const []});

  factory DuaCatalog.fromJson(Map<String, dynamic> json) => DuaCatalog(
    sections: [
      for (final section in json['sections'] as List<dynamic>)
        DuaSection(section['name'] as String, section['planet'] as String),
    ],
    duas: [
      for (final dua in json['duas'] as List<dynamic>)
        Dua.fromJson(dua as Map<String, dynamic>),
    ],
  );

  final List<DuaSection> sections;
  final List<Dua> duas;
}

/// Replace this implementation with the future service without changing UI.
abstract interface class DuaRepository {
  Future<DuaCatalog> load();
}

class AssetDuaRepository implements DuaRepository {
  const AssetDuaRepository();

  @override
  Future<DuaCatalog> load() async => DuaCatalog.fromJson(
    jsonDecode(await rootBundle.loadString('assets/data/duas/duas.json'))
        as Map<String, dynamic>,
  );
}

class DuaFavouritesRepository {
  const DuaFavouritesRepository();
  static const storageKey = 'adhkar.duas.favourites.v1';

  Future<List<String>> load() async => List.of(
    (await SharedPreferences.getInstance()).getStringList(storageKey) ?? [],
  );

  Future<void> save(List<String> ids) async {
    final saved = await (await SharedPreferences.getInstance()).setStringList(
      storageKey,
      ids.toSet().toList(),
    );
    if (!saved) throw StateError('Could not save dua favourites');
  }
}
