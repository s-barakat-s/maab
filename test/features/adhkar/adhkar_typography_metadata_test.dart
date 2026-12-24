import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/adhkar/data/repositories/adhkar_local_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('morning collection distinguishes Quran from ordinary Adhkar', () async {
    final morning = await AdhkarLocalRepository.loadCanonicalCategory('morning');
    final byId = {for (final item in morning.items) item.id: item};

    final ordinary = byId['seen-ar-morning-001']!;
    final kursi = byId['seen-ar-morning-002']!;
    final ikhlas = byId['seen-ar-morning-004']!;

    expect(ordinary.isQuran, isFalse);
    expect(AppFonts.editorialFor(ordinary.text), AppFonts.editorial);
    expect(kursi.isQuran, isTrue);
    expect(kursi.surah, 'البقرة');
    expect(kursi.ayahFrom, 255);
    expect(kursi.repeatCount, 1);
    expect(ikhlas.isQuran, isTrue);
    expect(ikhlas.surah, 'الإخلاص');
    expect(ikhlas.repeatCount, 3);
  });
}
