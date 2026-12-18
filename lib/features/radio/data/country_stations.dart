import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';

/// Official country Quran radio stations, verified live 2026-12-15.
///
/// Streams are the broadcasters' public live feeds (official CDN or the
/// stable Radiojar relay used by the station). Playback only; no recording
/// or redistribution. Rights for public/commercial release still need
/// written confirmation per broadcaster.
RadioStation _station(
  int index,
  String slug,
  String name,
  String country,
  String url,
  bool isPlaylist,
) =>
    RadioStation(
      stationId: 'country:$slug',
      providerStationId: -1000 - index,
      name: name,
      streamUri: Uri.parse(url),
      category: RadioCategory.countryStations,
      isPlaylist: isPlaylist,
      isEligible: true,
      country: country,
    );

final List<RadioStation> countryStations = [
  _station(0, 'eg-cairo', 'إذاعة القرآن الكريم من القاهرة', 'مصر',
      'https://stream.radiojar.com/8s5u5tpdtwzuv', false),
  _station(1, 'sa-quran', 'إذاعة القرآن الكريم السعودية', 'السعودية',
      'https://stream.radiojar.com/0tpy1h0kxtzuv', false),
  _station(2, 'kw-quran', 'إذاعة القرآن الكريم لدولة الكويت', 'الكويت',
      'https://kwtkrdota.cdn.mangomolo.com/qrrdo/qrrdo.stream_aac/chunklist.m3u8',
      true),
  _station(3, 'qa-quran', 'إذاعة القرآن الكريم قطر', 'قطر',
      'https://live.kwikmotion.com/qmcquranradiolive/quranradio/playlist.m3u8',
      true),
  _station(4, 'jo-quran', 'إذاعة القرآن الكريم الأردنية', 'الأردن',
      'https://jrtv-live.ercdn.net/jrradio/quranradio.m3u8', true),
  _station(5, 'om-quran', 'إذاعة القرآن الكريم سلطنة عمان', 'عُمان',
      'https://partwota.cdn.mgmlcdn.com/quranrdoorg/quranrdo.stream_aac/chunklist.m3u8',
      true),
  _station(6, 'bh-quran', 'إذاعة القرآن الكريم البحرين', 'البحرين',
      'https://5c7b683162943.streamlock.net/live/ngrp:radio-106-1_all/playlist.m3u8',
      true),
  _station(7, 'dz-quran', 'إذاعة القرآن الكريم الجزائرية', 'الجزائر',
      'https://webradio1.tda.dz:8001/Coran_64K.mp3', false),
  _station(8, 'ae-sharjah', 'إذاعة القرآن الكريم من الشارقة', 'الإمارات',
      'https://l3.itworkscdn.net/smcquranlive/quranradiolive/icecast.audio',
      false),
  _station(9, 'tn-zitouna', 'إذاعة الزيتونة للقرآن الكريم', 'تونس',
      'https://radio.radiotunisienne.tn/radiozaitouna', false),
];
