import 'package:flutter/material.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';

class HomeFeatureItem {
  const HomeFeatureItem({
    required this.feature,
    required this.label,
    required this.icon,
    required this.onTap,
    this.fallbackIcon,
    this.tabIndex,
  });

  final HomeFeature feature;
  final String label;
  final String? icon;
  final IconData? fallbackIcon;
  final VoidCallback onTap;
  final int? tabIndex;

  String? get category => switch (feature) {
    HomeFeature.quran => 'القرآن والعلم',
    HomeFeature.adhkar ||
    HomeFeature.tasbeeh ||
    HomeFeature.qibla => 'الصلاة والعبادات',
    HomeFeature.dailyWird ||
    HomeFeature.dailyDhikr ||
    HomeFeature.journey ||
    HomeFeature.calendar ||
    HomeFeature.tasbeehStatistics => 'يومك ومتابعتك',
    HomeFeature.radio => 'الاستماع والمساعدة',
    HomeFeature.appearance || HomeFeature.prayerTimes => null,
  };

  bool get quickAccessEligible => feature != HomeFeature.prayerTimes;

  List<String> get searchAliases => switch (feature) {
    HomeFeature.radio => const ['راديو', 'بث', 'استماع'],
    HomeFeature.tasbeeh => const ['سبحة', 'مسبحة', 'عداد'],
    HomeFeature.quran => const ['قران', 'مصحف', 'تلاوة', 'تفسير'],
    HomeFeature.adhkar => const ['ذكر', 'ورد', 'الصباح', 'المساء'],
    HomeFeature.calendar => const ['تاريخ', 'هجري'],
    HomeFeature.qibla => const ['قبله', 'الكعبة', 'بوصلة', 'اتجاه'],
    HomeFeature.appearance => const ['الإعدادات'],
    _ => const [],
  };

  bool matches(String normalizedQuery) => [
    label,
    ...searchAliases,
  ].any((text) => normalizeLauncherSearch(text).contains(normalizedQuery));
}

String normalizeLauncherSearch(String text) => text
    .replaceAll(RegExp(r'[\u0610-\u061a\u064b-\u065f\u0670\u06d6-\u06edـ]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll(RegExp('[ىئ]'), 'ي')
    .replaceAll('ؤ', 'و')
    .replaceAll('ة', 'ه')
    .trim();
