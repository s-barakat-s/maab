import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/qibla/domain/qibla_motion.dart';
import 'package:tasbeh/features/qibla/domain/qibla_reading.dart';

QiblaReading _left(double degrees, [QiblaStatus status = QiblaStatus.ready]) =>
    QiblaReading(status: status, heading: 136 - degrees, bearing: 136);

void _run(
  QiblaMotion motion,
  double seconds,
  QiblaReading reading, [
  void Function()? each,
]) {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    motion.advance(1 / 60, reading);
    each?.call();
  }
}

void main() {
  group('reading', () {
    test('takes the shorter way around north', () {
      expect(QiblaReading.shortestTurn(350), -10);
      expect(QiblaReading.shortestTurn(-350), 10);
      expect(QiblaReading.shortestTurn(180), 180);
      expect(
        const QiblaReading(
          status: QiblaStatus.ready,
          heading: 350,
          bearing: 10,
        ).remaining,
        20,
      );
    });

    test('names the direction', () {
      expect(QiblaReading.directionName(136), 'جنوب شرق');
      expect(QiblaReading.directionName(359), 'شمال');
      expect(QiblaReading.directionName(-90), 'غرب');
    });
  });

  group('arrival', () {
    test('needs a short stay, not a sweep past the qibla', () {
      final motion = QiblaMotion();
      _run(motion, 1, _left(30));
      for (var d = 30.0; d > -30; d -= 1) {
        motion.advance(1 / 60, _left(d));
      }
      expect(motion.arrivals, 0);
    });

    test('gives one arrival and survives a shaky hand', () {
      final motion = QiblaMotion();
      _run(motion, 1, _left(30));
      _run(motion, 2, _left(1));
      expect(motion.locked, isTrue);
      expect(motion.arrival, 1);
      for (final d in [5.0, -5.0, 4.0, -3.0]) {
        _run(motion, .3, _left(d));
      }
      expect(motion.locked, isTrue);
      expect(motion.arrivals, 1);
      expect(motion.angle.abs(), lessThan(.1));
    });

    test('leaves on a real turn and can arrive again', () {
      final motion = QiblaMotion();
      _run(motion, 2, _left(0));
      _run(motion, 1, _left(-20));
      expect(motion.locked, isFalse);
      expect(motion.arrival, 0);
      expect(motion.number, 20);
      expect(motion.turnRight, isFalse);
      _run(motion, 2, _left(0));
      expect(motion.arrivals, 2);
    });
  });

  test('the number does not flicker between two values', () {
    final motion = QiblaMotion();
    _run(motion, 1, _left(40));
    var changes = 0, last = motion.number;
    for (var i = 0; i < 40; i++) {
      _run(motion, .1, _left(i.isEven ? 40.45 : 40.55), () {
        if (motion.number != last) changes++;
        last = motion.number;
      });
    }
    expect(changes, 0);
  });

  test('turning past the back never sweeps the light across the page', () {
    final motion = QiblaMotion();
    _run(motion, 1, _left(170));
    expect(motion.turnRight, isTrue);
    _run(motion, 1, _left(185));
    expect(motion.turnRight, isTrue, reason: 'both ways are equal there');
    expect(motion.number, 175);
    var last = motion.position;
    for (var d = 185.0; d < 230; d += 1) {
      motion.advance(1 / 60, _left(d));
      if ((motion.position - last).abs() > .05) {
        expect(motion.presence, 0, reason: 'it moves only while unseen');
      }
      last = motion.position;
    }
    _run(motion, 1, _left(230));
    expect(motion.turnRight, isFalse);
    expect(motion.number, 130);
    expect(motion.presence, 1);
  });

  test('scenes change only while nothing is visible, and always finish', () {
    final motion = QiblaMotion();
    var scene = QiblaStatus.needsLocation;
    _run(motion, 1, _left(0, scene));
    for (final next in [
      QiblaStatus.ready,
      QiblaStatus.needsCalibration,
      QiblaStatus.noCompass,
      QiblaStatus.ready,
    ]) {
      _run(motion, 1.5, _left(60, next), () {
        if (motion.scene != scene) {
          expect(motion.sceneOpacity, lessThan(.01));
          scene = motion.scene;
        }
      });
      expect(motion.scene, next);
      expect(motion.sceneOpacity, 1);
    }
  });

  test('a scene that returns before it has left simply comes back', () {
    final motion = QiblaMotion();
    _run(motion, 1, _left(60));
    _run(motion, .1, _left(60, QiblaStatus.needsCalibration));
    expect(motion.sceneOpacity, lessThan(1));
    _run(motion, 1, _left(60));
    expect(motion.scene, QiblaStatus.ready);
    expect(motion.sceneOpacity, 1);
  });

  test('comes to rest, so nothing is drawn for nothing', () {
    final motion = QiblaMotion();
    for (final d in [0.0, 2.9, 5.0, 42.0, 178.0, -60.0]) {
      _run(motion, 4, _left(d));
      expect(motion.moving, isFalse, reason: 'at $d');
    }
    for (final status in QiblaStatus.values) {
      _run(motion, 4, _left(20, status));
      expect(motion.moving, isFalse, reason: '$status');
    }
  });

  test('moves smoothly: no jump between frames at any turning speed', () {
    final motion = QiblaMotion();
    _run(motion, 1, _left(80));
    var last = motion.position;
    for (var d = 80.0; d > -80; d -= 1.5) {
      motion.advance(1 / 60, _left(d));
      expect((motion.position - last).abs(), lessThan(.08));
      last = motion.position;
    }
  });
}
