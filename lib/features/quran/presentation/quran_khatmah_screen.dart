import 'package:flutter/material.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/quran/presentation/khatmah/khatmah_card.dart';
import 'package:tasbeh/features/quran/presentation/khatmah/khatmah_desk.dart';
import 'package:tasbeh/features/quran/presentation/khatmah/khatmah_page.dart';

/// The khatmah, as a card inside the Quran's tabs or as a page of its own.
final class QuranKhatmahScreen extends StatefulWidget {
  const QuranKhatmahScreen({
    required this.store,
    this.dataLoader,
    this.embedded = false,
    this.onOpenPage,
    this.activation = 0,
    @visibleForTesting this.pageCompletionHandler,
    @visibleForTesting this.khatmahDeleter,
    super.key,
  });
  final QuranAnnotationStore store;
  final Future<(QuranKhatmah?, List<QuranKhatmah>, QuranReadingPosition?)>
  Function()?
  dataLoader;
  final bool embedded;
  final Future<void> Function(int page)? onOpenPage;

  /// Bumped by the hosting Hub whenever this screen's tab is activated
  /// again (tab switch or return from a pushed route). A changed value
  /// triggers exactly one silent reload of personal data.
  final int activation;
  final Future<void> Function(String khatmahId, int page, bool completed)?
  pageCompletionHandler;

  /// Test seam for the active-khatmah abandonment action. When null the
  /// screen deletes through [store].
  @visibleForTesting
  final Future<void> Function(String khatmahId)? khatmahDeleter;
  @override
  State<QuranKhatmahScreen> createState() => _QuranKhatmahScreenState();
}

class _QuranKhatmahScreenState extends State<QuranKhatmahScreen> {
  late final _desk = KhatmahDesk(
    load: _load,
    create: (dailyPages) async {
      await widget.store.createKhatmah(dailyGoalPages: dailyPages);
    },
    mark: (id, page, read) =>
        widget.pageCompletionHandler?.call(id, page, read) ??
        widget.store.setKhatmahPageCompleted(id, page, read),
    delete: (id) =>
        widget.khatmahDeleter?.call(id) ?? widget.store.deleteActiveKhatmah(),
    openPage: _openPage,
  );

  Future<KhatmahData> _load() async {
    if (widget.dataLoader case final loader?) return loader();
    return (
      await widget.store.loadActiveKhatmah(),
      await widget.store.loadKhatmahHistory(),
      await widget.store.loadReadingPosition(),
    );
  }

  Future<void> _openPage(int page) async {
    if (widget.onOpenPage case final open?) {
      await open(page);
    } else if (mounted) {
      Navigator.pop(context, page);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: widget.embedded
        ? KhatmahTab(desk: _desk, activation: widget.activation)
        : KhatmahPage(desk: _desk, activation: widget.activation),
  );
}
