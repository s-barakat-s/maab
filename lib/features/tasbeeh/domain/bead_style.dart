/// The bead materials offered in "شكل السبحة". Independent from the dhikr.
enum BeadStyle {
  emerald('زمرد', 0xFF2EBE8A, 0xFF28966E, 0xFF46B487, .34, .20),
  amber('كهرمان', 0xFFF6A632, 0xFFE29228, 0xFFF0AA46, .20, .26),
  agate('عقيق', 0xFFE24632, 0xFFB93C2D, 0xFFE67864, .24, .20),
  sapphire('لازورد', 0xFF427AF4, 0xFF325FC8, 0xFF6E96F0, .28, .20),
  pearl('لؤلؤ', 0xFFDED0B8, 0xFF968C78, 0xFFD2BE96, .24, .24),
  onyx('أونكس', 0xFF788682, 0xFF5A6E69, 0xFF8CA096, .26, .22);

  const BeadStyle(
    this.label,
    this.glow,
    this.ambientDark,
    this.ambientLight,
    this.ambientDarkOpacity,
    this.ambientLightOpacity,
  );

  final String label;

  /// Coloured light the bead throws below itself (ARGB).
  final int glow;

  /// Large soft light behind the number (ARGB, and its opacity).
  final int ambientDark;
  final int ambientLight;
  final double ambientDarkOpacity;
  final double ambientLightOpacity;

  String get beadAsset => 'assets/tasbeeh/bead_$name.png';
  String get imamAsset => 'assets/tasbeeh/imam_$name.png';
}
