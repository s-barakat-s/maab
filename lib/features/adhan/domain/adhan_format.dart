/// App-made numbers of the adhan pages. Western digits, as in the design.
abstract final class AdhanFormat {
  /// 17:02 is shown as 5:02.
  static String clock(DateTime time) {
    final hour = time.hour % 12;
    return '${hour == 0 ? 12 : hour}:${_two(time.minute)}';
  }

  /// 72 minutes are shown as 1:12.
  static String span(num minutes) {
    final whole = minutes < 0 ? 0 : minutes.round();
    return '${whole ~/ 60}:${_two(whole % 60)}';
  }

  static String minutes(int value) =>
      value <= 10 ? '$value دقائق' : '$value دقيقة';

  static String _two(int value) => value.toString().padLeft(2, '0');
}
