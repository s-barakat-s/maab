import 'package:meta/meta.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

@immutable
final class QuranAudioReciter {
  const QuranAudioReciter({required this.editionId, required this.nameArabic});

  static const providerId = 'islamic_network';
  static const providerName = 'Al Quran Cloud / Islamic Network';
  static const bitrateKbps = 128;
  static final termsUri = Uri.https('alquran.cloud', '/terms-and-conditions');

  final String editionId;
  final String nameArabic;

  static const alafasy = QuranAudioReciter(
    editionId: 'ar.alafasy',
    nameArabic: 'مشاري راشد العفاسي',
  );
  static const husary = QuranAudioReciter(
    editionId: 'ar.husary',
    nameArabic: 'محمود خليل الحصري',
  );
  static const maherMuaiqly = QuranAudioReciter(
    editionId: 'ar.mahermuaiqly',
    nameArabic: 'ماهر المعيقلي',
  );
  static const hudhaify = QuranAudioReciter(
    editionId: 'ar.hudhaify',
    nameArabic: 'علي بن عبدالرحمن الحذيفي',
  );

  static const available = [alafasy, husary, maherMuaiqly, hudhaify];

  static QuranAudioReciter fromEditionId(String? value) => available.firstWhere(
    (reciter) => reciter.editionId == value,
    orElse: () => alafasy,
  );
}

@immutable
final class QuranAudioRecording {
  const QuranAudioRecording({
    required this.ayahKey,
    required this.globalAyahNumber,
    this.reciter = QuranAudioReciter.alafasy,
  }) : assert(globalAyahNumber >= 1 && globalAyahNumber <= 6236);

  static const providerId = 'islamic_network';
  static const providerName = 'Al Quran Cloud / Islamic Network';
  static const editionId = 'ar.alafasy';
  static const reciterNameArabic = 'مشاري راشد العفاسي';
  static const bitrateKbps = 128;
  static final termsUri = Uri.https('alquran.cloud', '/terms-and-conditions');

  final AyahKey ayahKey;
  final int globalAyahNumber;
  final QuranAudioReciter reciter;

  Uri get sourceUri => Uri.https(
    'cdn.islamic.network',
    '/quran/audio/$bitrateKbps/${reciter.editionId}/$globalAyahNumber.mp3',
  );

  String get identity =>
      '$providerId:${reciter.editionId}:$bitrateKbps:'
      '${ayahKey.serialize()}:$globalAyahNumber';
}

@immutable
final class CachedQuranAudioRecording {
  const CachedQuranAudioRecording({
    required this.recording,
    required this.fileUri,
    required this.sha256,
    required this.sizeBytes,
  });

  final QuranAudioRecording recording;
  final Uri fileUri;

  /// Locally computed cache-integrity checksum, not provider authentication.
  final String sha256;
  final int sizeBytes;
}
