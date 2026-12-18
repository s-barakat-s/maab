import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/data/radio_search.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_reciter_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_screen_shell.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_filter_sheet.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_reciter_card.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_search_bar.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_station_tile.dart';
import '../radio_presentation_utils.dart';

class RadioSearchScreen extends StatefulWidget {
  const RadioSearchScreen({required this.scope, super.key});

  final RadioFeatureScope scope;

  @override
  State<RadioSearchScreen> createState() => _RadioSearchScreenState();
}

class _RadioSearchScreenState extends State<RadioSearchScreen> {
  final _controller = TextEditingController();
  RadioFilterSelection _filters = const RadioFilterSelection();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  List<RadioStation> get _results => RadioSearch.search(
    stations: widget.scope.repository.eligibleStations,
    query: _controller.text,
    category: _filters.category,
    reciterCode: _filters.reciterCode,
    riwayahCode: _filters.riwayahCode,
  );

  Future<void> _filter() async {
    final value = await showRadioFilterSheet(
      context: context,
      stations: widget.scope.repository.eligibleStations,
      initial: _filters,
    );
    if (value != null && mounted) setState(() => _filters = value);
  }

  Map<String, List<RadioStation>> _groups(List<RadioStation> stations) {
    final groups = <String, List<RadioStation>>{};
    for (final station in stations) {
      final code = station.reciterCode;
      if (code == null || code.isEmpty) continue;
      groups.putIfAbsent(code, () => []).add(station);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    final groups = _controller.text.trim().isEmpty
        ? const <String, List<RadioStation>>{}
        : _groups(results);
    return RadioScreenShell(
      title: 'البحث في الإذاعات',
      subtitle: '${results.length} نتيجة',
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
            sliver: SliverToBoxAdapter(
              child: RadioSearchBar(
                controller: _controller,
                autofocus: true,
                onFilter: _filter,
              ),
            ),
          ),
          if (!_filters.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Icon(
                      Icons.filter_alt_rounded,
                      color: context.appColors.primary,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(child: Text('توجد فلاتر مطبقة')),
                    TextButton(
                      onPressed: () => setState(
                        () => _filters = const RadioFilterSelection(),
                      ),
                      child: const Text('إعادة الضبط'),
                    ),
                  ],
                ),
              ),
            ),
          if (groups.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final entry = groups.entries.elementAt(index);
                  final name =
                      entry.value.first.reciterName ?? radioStationDisplayName(entry.value.first);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: RadioReciterCard(
                      reciterName: name,
                      stations: entry.value,
                      onTap: () => Navigator.of(context).push(
                        radioFadeRoute(
                          RadioReciterScreen(
                            scope: widget.scope,
                            reciterCode: entry.key,
                          ),
                        ),
                      ),
                    ),
                  );
                }, childCount: groups.length),
              ),
            ),
          if (results.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: _SearchEmpty(),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final station = results[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: RadioStationTile(
                      scope: widget.scope,
                      station: station,
                      tuningScope: results,
                      scopeLabel: 'نتائج البحث',
                    ),
                  );
                }, childCount: results.length),
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchEmpty extends StatelessWidget {
  const _SearchEmpty();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 46,
            color: context.appColors.textSecondary,
          ),
          const SizedBox(height: 12),
          const Text('لا توجد إذاعات مطابقة لبحثك'),
        ],
      ),
    ),
  );
}
