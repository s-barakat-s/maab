import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/mushaf/qpc_v4_tajweed_pack.dart';

/// Loads exact Ayah artwork from the research QPC page rasters and authored
/// semantic geometry. The resulting object can paint into either a widget or a
/// future share-image canvas without re-typesetting Quran text.
final class QpcAyahArtworkController {
  QpcAyahArtworkController({
    required QpcV4TajweedGeometrySource source,
    this.maximumDecodedPages = 3,
  }) : _source = source,
       assert(maximumDecodedPages > 0);

  final QpcV4TajweedGeometrySource _source;
  final int maximumDecodedPages;
  final LinkedHashMap<int, _CachedPage> _pages = LinkedHashMap();
  final Map<int, Future<_CachedPage>> _pageLoads = {};
  var _disposed = false;

  Future<QpcAyahArtwork> load(AyahKey key, {int? pageHint}) async {
    if (_disposed) throw StateError('QPC Ayah artwork controller is disposed');
    final pageNumbers = await _locatePages(key, pageHint: pageHint);
    final acquired = <_CachedPage>[];
    try {
      for (final pageNumber in pageNumbers) {
        acquired.add(await _acquirePage(pageNumber));
      }
      final markerCount = acquired.fold<int>(
        0,
        (count, cached) =>
            count +
            cached.page.geometry.ayahMarkerRegions
                .where((marker) => marker.key == key)
                .length,
      );
      if (markerCount != 1) {
        throw StateError(
          'QPC artwork for $key must have exactly one authored Ayah marker',
        );
      }
      final segments = <_ArtworkSegment>[];
      for (final cached in acquired) {
        segments.addAll(_extractSegments(cached.page, key));
      }
      if (segments.isEmpty) {
        throw StateError('QPC geometry has no drawable artwork for $key');
      }
      final width = segments.fold<double>(
        0,
        (value, segment) =>
            value > segment.source.width ? value : segment.source.width,
      );
      var y = 0.0;
      final positioned = <_ArtworkSegment>[];
      for (var index = 0; index < segments.length; index++) {
        final segment = segments[index];
        positioned.add(
          segment.positioned(Offset(width - segment.source.width, y)),
        );
        y += segment.source.height;
        if (index != segments.length - 1) y += _lineGap;
      }
      var released = false;
      return QpcAyahArtwork._(
        key: key,
        sourcePages: List.unmodifiable(pageNumbers),
        size: Size(width, y),
        segments: List.unmodifiable(positioned),
        release: () {
          if (released) return;
          released = true;
          for (final page in acquired) {
            _releasePage(page);
          }
        },
      );
    } on Object {
      for (final page in acquired) {
        _releasePage(page);
      }
      rethrow;
    }
  }

  Future<List<int>> _locatePages(AyahKey key, {int? pageHint}) async {
    final manifest = await _source.loadManifest();
    var located = 0;
    if (pageHint != null && pageHint >= 1 && pageHint <= manifest.pageCount) {
      final geometry = await _source.loadPageGeometry(pageHint);
      if (_contains(geometry, key)) {
        located = pageHint;
      } else {
        final adjacent = key.compareTo(geometry.lastAyah) > 0
            ? pageHint + 1
            : key.compareTo(geometry.firstAyah) < 0
            ? pageHint - 1
            : 0;
        if (adjacent >= 1 && adjacent <= manifest.pageCount) {
          final adjacentGeometry = await _source.loadPageGeometry(adjacent);
          if (_contains(adjacentGeometry, key)) located = adjacent;
        }
      }
    }
    var low = 1;
    var high = manifest.pageCount;
    while (located == 0 && low <= high) {
      final middle = low + ((high - low) >> 1);
      final geometry = await _source.loadPageGeometry(middle);
      if (key.compareTo(geometry.firstAyah) < 0) {
        high = middle - 1;
      } else if (key.compareTo(geometry.lastAyah) > 0) {
        low = middle + 1;
      } else if (_contains(geometry, key)) {
        located = middle;
      } else {
        throw StateError(
          'QPC page $middle bounds contain $key without authored Ayah geometry',
        );
      }
    }
    if (located == 0) {
      throw StateError('No QPC source page contains $key');
    }

    var first = located;
    while (first > 1 &&
        _contains(await _source.loadPageGeometry(first - 1), key)) {
      first--;
    }
    var last = located;
    while (last < manifest.pageCount &&
        _contains(await _source.loadPageGeometry(last + 1), key)) {
      last++;
    }
    return [for (var page = first; page <= last; page++) page];
  }

  bool _contains(QpcPageGeometry geometry, AyahKey key) =>
      geometry.ayahRegions.any((region) => region.key == key);

  Future<_CachedPage> _acquirePage(int pageNumber) async {
    final cached = _pages.remove(pageNumber);
    if (cached != null) {
      cached.references++;
      _pages[pageNumber] = cached;
      return cached;
    }
    final page = await (_pageLoads[pageNumber] ??= _loadPage(pageNumber));
    if (_disposed) {
      _evictUnreferenced();
      throw StateError('QPC Ayah artwork controller is disposed');
    }
    page.references++;
    _touch(page);
    _evictUnreferenced();
    return page;
  }

  Future<_CachedPage> _loadPage(int pageNumber) async {
    try {
      final page = _CachedPage(await _source.loadPage(pageNumber));
      if (_disposed) {
        page.page.image.dispose();
        throw StateError('QPC Ayah artwork controller is disposed');
      }
      _pages[pageNumber] = page;
      return page;
    } finally {
      _pageLoads.remove(pageNumber);
    }
  }

  void _touch(_CachedPage page) {
    _pages.remove(page.page.geometry.pageNumber);
    _pages[page.page.geometry.pageNumber] = page;
  }

  void _releasePage(_CachedPage page) {
    if (page.references > 0) page.references--;
    _evictUnreferenced();
  }

  void _evictUnreferenced() {
    while (_pages.length > (_disposed ? 0 : maximumDecodedPages)) {
      int? victim;
      for (final entry in _pages.entries) {
        if (entry.value.references == 0) {
          victim = entry.key;
          break;
        }
      }
      if (victim == null) return;
      _pages.remove(victim)?.page.image.dispose();
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _evictUnreferenced();
  }
}

@immutable
final class QpcAyahArtwork {
  const QpcAyahArtwork._({
    required this.key,
    required this.sourcePages,
    required this.size,
    required List<_ArtworkSegment> segments,
    required VoidCallback release,
  }) : _segments = segments,
       _release = release;

  final AyahKey key;
  final List<int> sourcePages;
  final Size size;
  final List<_ArtworkSegment> _segments;
  final VoidCallback _release;

  /// Paints source pixels proportionally into [destination]. This is also the
  /// shared API intended for a future Ayah-image composition canvas.
  void paint(Canvas canvas, Rect destination) {
    if (size.isEmpty || destination.isEmpty) return;
    final scale = destination.width / size.width;
    final fittedHeight = size.height * scale;
    final top = destination.top + (destination.height - fittedHeight) / 2;
    for (final segment in _segments) {
      final target = Rect.fromLTWH(
        destination.left + segment.offset.dx * scale,
        top + segment.offset.dy * scale,
        segment.source.width * scale,
        segment.source.height * scale,
      );
      canvas.drawImageRect(
        segment.image,
        segment.source,
        target,
        Paint()..filterQuality = FilterQuality.high,
      );
    }
  }

  void dispose() => _release();
}

final class QpcAyahArtworkView extends StatelessWidget {
  const QpcAyahArtworkView({required this.artwork, super.key});

  final QpcAyahArtwork artwork;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = artwork.size.width
          .clamp(1.0, constraints.maxWidth)
          .toDouble();
      final scale = width / artwork.size.width;
      return Center(
        child: SizedBox(
          width: width,
          height: artwork.size.height * scale,
          child: RepaintBoundary(
            child: CustomPaint(painter: _QpcAyahArtworkPainter(artwork)),
          ),
        ),
      );
    },
  );
}

final class _QpcAyahArtworkPainter extends CustomPainter {
  const _QpcAyahArtworkPainter(this.artwork);

  final QpcAyahArtwork artwork;

  @override
  void paint(Canvas canvas, Size size) =>
      artwork.paint(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_QpcAyahArtworkPainter oldDelegate) =>
      !identical(oldDelegate.artwork, artwork);
}

final class _CachedPage {
  _CachedPage(this.page);

  final QpcPreparedPage page;
  var references = 0;
}

@immutable
final class _ArtworkSegment {
  const _ArtworkSegment({
    required this.image,
    required this.source,
    this.offset = Offset.zero,
  });

  final ui.Image image;
  final Rect source;
  final Offset offset;

  _ArtworkSegment positioned(Offset value) =>
      _ArtworkSegment(image: image, source: source, offset: value);
}

List<_ArtworkSegment> _extractSegments(QpcPreparedPage page, AyahKey key) {
  final geometry = page.geometry;
  final region = geometry.ayahRegions.where((value) => value.key == key).first;
  final markers = geometry.ayahMarkerRegions
      .where((value) => value.key == key)
      .map((value) => value.bounds.rect)
      .toList(growable: false);
  final foreign = <Rect>[
    for (final word in geometry.wordRegions)
      if (word.key.ayahKey != key) word.bounds.rect,
    for (final marker in geometry.ayahMarkerRegions)
      if (marker.key != key) marker.bounds.rect,
  ];
  final lines = [...region.lineBounds]..sort((a, b) => a.y.compareTo(b.y));
  return [
    for (final line in lines)
      _ArtworkSegment(
        image: page.image,
        source: _safeSourceRect(
          line.rect,
          markers: markers,
          foreign: foreign,
          geometry: geometry,
        ),
      ),
  ];
}

Rect _safeSourceRect(
  Rect line, {
  required List<Rect> markers,
  required List<Rect> foreign,
  required QpcPageGeometry geometry,
}) {
  var target = line;
  for (final marker in markers) {
    if (_verticalOverlap(marker, line) > 0) {
      target = target.expandToInclude(marker);
    }
  }
  var left = target.left - _horizontalPadding;
  var right = target.right + _horizontalPadding;
  for (final other in foreign) {
    if (_verticalOverlap(other, target) <= 0) continue;
    if (other.right <= target.left) {
      left = left.clamp(other.right, target.left).toDouble();
    }
    if (other.left >= target.right) {
      right = right.clamp(target.right, other.left).toDouble();
    }
  }
  final canonical = Rect.fromLTRB(
    left,
    target.top - _verticalPadding,
    right,
    target.bottom + _verticalPadding,
  ).intersect(geometry.imageRect);
  if (canonical.isEmpty) {
    throw StateError('QPC Ayah crop lies outside page image bounds');
  }
  return canonical.shift(-geometry.cropOrigin);
}

double _verticalOverlap(Rect first, Rect second) =>
    (first.bottom < second.bottom ? first.bottom : second.bottom) -
    (first.top > second.top ? first.top : second.top);

const _horizontalPadding = 2.0;
const _verticalPadding = 5.0;
const _lineGap = 10.0;
