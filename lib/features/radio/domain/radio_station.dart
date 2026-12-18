import 'package:tasbeh/features/radio/domain/radio_category.dart';

/// One MP3Quran V4 radio station record.
///
/// The model mirrors the provider payload: no country, artwork, bitrate,
/// recitation style, or station language is inferred, and optional provider
/// metadata stays nullable.
class RadioStation {
  const RadioStation({
    required this.stationId,
    required this.providerStationId,
    required this.name,
    required this.streamUri,
    required this.category,
    required this.isPlaylist,
    required this.isEligible,
    this.reciterId,
    this.reciterCode,
    this.reciterName,
    this.recitationId,
    this.recitationCode,
    this.riwayahCode,
    this.riwayahName,
    this.qiraah,
    this.country,
  });

  /// Stable local identity for the station:
  /// `mp3quran:v4:<providerStationId>`.
  ///
  /// Identity is never derived from the display name or the stream URL, and
  /// V3 numeric IDs are never used.
  final String stationId;

  /// The provider's numeric V4 station ID.
  final int providerStationId;

  /// Original provider display name, preserved unchanged.
  final String name;

  /// Original provider stream URL.
  final Uri streamUri;

  /// Internal category resolved from the provider `category.code`.
  final RadioCategory category;

  /// Provider `is_playlist` flag.
  final bool isPlaylist;

  /// Whether this station is admitted to eligible discovery and
  /// playback-facing lookup.
  ///
  /// Eligibility is never proof of stream availability or production rights
  /// approval, and a station is never assumed to be currently online merely
  /// because it appears in the catalog.
  final bool isEligible;

  /// Provider `reciter.id` when supplied.
  final int? reciterId;

  /// Provider `reciter.code` when supplied.
  final String? reciterCode;

  /// Provider `reciter.name` when supplied.
  final String? reciterName;

  /// Provider `recitation.id` when supplied.
  final int? recitationId;

  /// Provider `recitation.code`; may be null even when the recitation
  /// object itself exists.
  final String? recitationCode;

  /// Provider `riwayah.code` when supplied.
  final String? riwayahCode;

  /// Provider `riwayah.name` when supplied.
  final String? riwayahName;

  /// Provider `riwayah.qiraah` when supplied as a string.
  final String? qiraah;

  /// Country label for official country stations; null otherwise.
  final String? country;

  /// Builds the stable identity for a provider station ID.
  static String stationIdFor(int providerStationId) =>
      'mp3quran:v4:$providerStationId';

  /// Returns a copy with a different admission flag.
  ///
  /// Reserved for the catalog admission policy; identity and provider
  /// metadata fields are copied unchanged.
  RadioStation withEligibility(bool value) => RadioStation(
        stationId: stationId,
        providerStationId: providerStationId,
        name: name,
        streamUri: streamUri,
        category: category,
        isPlaylist: isPlaylist,
        isEligible: value,
        reciterId: reciterId,
        reciterCode: reciterCode,
        reciterName: reciterName,
        recitationId: recitationId,
        recitationCode: recitationCode,
        riwayahCode: riwayahCode,
        riwayahName: riwayahName,
        qiraah: qiraah,
        country: country,
      );
}
