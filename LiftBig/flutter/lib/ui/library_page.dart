import 'package:flutter/material.dart';

import '../catalog/custom_library.dart';
import '../catalog/lift_search.dart';
import '../catalog/liftbig_catalog.dart';
import '../journal/journal_repository.dart';
import '../theme.dart';
import '../utils/youtube_video_id.dart';
import 'catalog_load_state.dart';
import 'edit_custom_lift_sheet.dart';
import 'exercise_tutorial.dart';
import 'keyboard_dismiss.dart';
import 'lift_type_icon.dart';
import 'liftbig_sheet.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.journal});

  final JournalRepository journal;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _query = TextEditingController();
  String _muscle = 'all';
  var _sort = LibrarySort.alphabetical;
  final _equipmentFilters = <String>{};
  final _tagFilters = <String>{};
  List<LibraryLift> _custom = const [];
  Map<String, String> _recent = const {};
  var _loadingCustom = true;

  @override
  void initState() {
    super.initState();
    _reloadCustom();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _reloadCustom() async {
    final custom = await widget.journal.listCustomLifts();
    final recent = await widget.journal.recentLiftUsage();
    if (!mounted) return;
    setState(() {
      _custom = custom;
      _recent = recent;
      _loadingCustom = false;
    });
  }

  Future<void> _openFilters(LiftBigCatalog catalog) async {
    final equipment = {..._equipmentFilters};
    final tags = {..._tagFilters};
    final applied = await showLiftBigSheet<bool>(
      context,
      builder: (context) => SizedBox(
        height: liftBigPreferredHeight(context, 0.75),
        child: _LibraryFilterSheet(
          equipmentTypes: catalog.equipmentTypes,
          equipment: equipment,
          tags: tags,
        ),
      ),
    );
    if (applied != true || !mounted) return;
    setState(() {
      _equipmentFilters
        ..clear()
        ..addAll(equipment);
      _tagFilters
        ..clear()
        ..addAll(tags);
    });
  }

  Future<void> _editCustom(LibraryLift? lift, LiftBigCatalog catalog) async {
    final saved = await showEditCustomLiftSheet(
      context,
      journal: widget.journal,
      catalog: catalog,
      initial: lift,
    );
    if (saved == null || !mounted) return;
    await _reloadCustom();
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDismiss(
      child: CatalogLoadScope(
        builder: (context, catalog) => _LibraryBody(
          catalog: catalog,
          custom: _custom,
          loadingCustom: _loadingCustom,
          query: _query,
          muscle: _muscle,
          sort: _sort,
          equipmentFilters: _equipmentFilters,
          tagFilters: _tagFilters,
          recent: _recent,
          onMuscleChanged: (value) => setState(() => _muscle = value),
          onSortChanged: (value) => setState(() => _sort = value),
          onQueryChanged: () => setState(() {}),
          onOpenFilters: () => _openFilters(catalog),
          onEditCustom: (lift) => _editCustom(lift, catalog),
          onAddCustom: () => _editCustom(null, catalog),
        ),
      ),
    );
  }
}

class _LibraryBody extends StatelessWidget {
  const _LibraryBody({
    required this.catalog,
    required this.custom,
    required this.loadingCustom,
    required this.query,
    required this.muscle,
    required this.sort,
    required this.equipmentFilters,
    required this.tagFilters,
    required this.recent,
    required this.onMuscleChanged,
    required this.onSortChanged,
    required this.onQueryChanged,
    required this.onOpenFilters,
    required this.onEditCustom,
    required this.onAddCustom,
  });

  final LiftBigCatalog catalog;
  final List<LibraryLift> custom;
  final bool loadingCustom;
  final TextEditingController query;
  final String muscle;
  final LibrarySort sort;
  final Set<String> equipmentFilters;
  final Set<String> tagFilters;
  final Map<String, String> recent;
  final ValueChanged<String> onMuscleChanged;
  final ValueChanged<LibrarySort> onSortChanged;
  final VoidCallback onQueryChanged;
  final VoidCallback onOpenFilters;
  final ValueChanged<LibraryLift> onEditCustom;
  final VoidCallback onAddCustom;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final merged = [...catalog.lifts, ...custom];
    final searched = searchLifts(merged, query.text);
    final filtered = applyLibraryFilters(
      lifts: searched,
      muscle: muscle,
      equipmentFilters: equipmentFilters,
      tagFilters: tagFilters,
    );
    final sorted = sortLibraryLifts(
      lifts: filtered,
      sort: sort,
      lastUsedByIdOrName: recent,
    );
    final filterCount = equipmentFilters.length + tagFilters.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Lift Library',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onAddCustom,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Custom'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: query,
                decoration: const InputDecoration(
                  labelText: 'Search Lifts',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (_) => onQueryChanged(),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onOpenFilters,
                      icon: const Icon(Icons.filter_list, size: 18),
                      label: Text(
                        filterCount == 0
                            ? 'Filter'
                            : 'Filter ($filterCount)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PopupMenuButton<LibrarySort>(
                      initialValue: sort,
                      onSelected: onSortChanged,
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: LibrarySort.alphabetical,
                          child: Text('Alphabetical'),
                        ),
                        const PopupMenuItem(
                          value: LibrarySort.equipment,
                          child: Text('Equipment'),
                        ),
                        const PopupMenuItem(
                          value: LibrarySort.muscleGroup,
                          child: Text('Muscle group'),
                        ),
                        const PopupMenuItem(
                          value: LibrarySort.recentlyUsed,
                          child: Text('Recently used'),
                        ),
                      ],
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          isDense: true,
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.sort, size: 18),
                            const SizedBox(width: 8),
                            Expanded(child: Text(_sortLabel(sort))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              _MuscleChip(
                label: 'All',
                selected: muscle == 'all',
                onTap: () => onMuscleChanged('all'),
              ),
              _MuscleChip(
                label: 'Cardio',
                selected: muscle == 'cardio',
                onTap: () => onMuscleChanged('cardio'),
              ),
              for (final entry in muscleGroupLabels.entries)
                _MuscleChip(
                  label: entry.value,
                  selected: muscle == entry.key,
                  onTap: () => onMuscleChanged(entry.key),
                ),
              _MuscleChip(
                label: 'Custom',
                selected: muscle == 'custom',
                onTap: () => onMuscleChanged('custom'),
              ),
            ],
          ),
        ),
        Expanded(
          child: loadingCustom
              ? const Center(child: CircularProgressIndicator())
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: sorted.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final lift = sorted[index];
                    final customLift = isCustomLibraryId(lift.id);
                    return Material(
                      color: colors.card,
                      borderRadius: BorderRadius.circular(12),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              colors.primary.withValues(alpha: 0.14),
                          foregroundColor: colors.primary,
                          child: LiftTypeGlyph.forLift(lift, size: 20),
                        ),
                        title: Text(lift.name),
                        subtitle: Text(
                          [
                            if (customLift) 'Custom',
                            if (lift.equipment.isNotEmpty) lift.equipment,
                            ...lift.muscleGroups.map(
                              (group) => muscleGroupLabels[group] ?? group,
                            ),
                          ].join(' · '),
                          style: TextStyle(color: colors.muted),
                        ),
                        trailing: customLift
                            ? IconButton(
                                tooltip: 'Edit custom lift',
                                onPressed: () => onEditCustom(lift),
                                icon: Icon(
                                  Icons.edit_outlined,
                                  color: colors.primary,
                                ),
                              )
                            : null,
                        onTap: () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => LiftDetailPage(lift: lift),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  String _sortLabel(LibrarySort sort) {
    return switch (sort) {
      LibrarySort.alphabetical => 'A–Z',
      LibrarySort.equipment => 'Equipment',
      LibrarySort.muscleGroup => 'Muscle',
      LibrarySort.recentlyUsed => 'Recent',
    };
  }
}

class _LibraryFilterSheet extends StatefulWidget {
  const _LibraryFilterSheet({
    required this.equipmentTypes,
    required this.equipment,
    required this.tags,
  });

  final List<String> equipmentTypes;
  final Set<String> equipment;
  final Set<String> tags;

  @override
  State<_LibraryFilterSheet> createState() => _LibraryFilterSheetState();
}

class _LibraryFilterSheetState extends State<_LibraryFilterSheet> {
  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        const Text(
          'Filter lifts',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Pick equipment and tags. Leave empty to keep everything.',
          style: TextStyle(color: colors.muted, height: 1.35),
        ),
        const SizedBox(height: 14),
        Text(
          'Equipment',
          style: TextStyle(fontWeight: FontWeight.w800, color: colors.primary),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in widget.equipmentTypes)
              FilterChip(
                label: Text(type),
                selected: widget.equipment.contains(type),
                onSelected: (selected) => setState(() {
                  if (selected) {
                    widget.equipment.add(type);
                  } else {
                    widget.equipment.remove(type);
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Tags',
          style: TextStyle(fontWeight: FontWeight.w800, color: colors.primary),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in libraryFilterTags)
              FilterChip(
                label: Text(tag),
                selected: widget.tags.contains(tag),
                onSelected: (selected) => setState(() {
                  if (selected) {
                    widget.tags.add(tag);
                  } else {
                    widget.tags.remove(tag);
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  setState(() {
                    widget.equipment.clear();
                    widget.tags.clear();
                  });
                },
                child: const Text('Clear'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Apply'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class LiftDetailPage extends StatelessWidget {
  const LiftDetailPage({super.key, required this.lift});

  final LibraryLift lift;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(lift.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (lift.summary.trim().isNotEmpty)
            Text(lift.summary, style: const TextStyle(fontSize: 16)),
          if (lift.instructions.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text(
              'How to Perform It',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < lift.instructions.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('${i + 1}. ${lift.instructions[i]}'),
              ),
          ],
          if (lift.cues.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Cues',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            for (final cue in lift.cues)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• $cue'),
              ),
          ],
          if (lift.tips.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Tips',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            for (final tip in lift.tips)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• $tip'),
              ),
          ],
          if (youtubeVideoIdFromUrl(lift.tutorialUrl) case final videoId?) ...[
            const SizedBox(height: 20),
            const Text(
              'Tutorial',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            ExerciseTutorial(url: lift.tutorialUrl, videoId: videoId),
          ],
          if (isCustomLibraryId(lift.id) &&
              lift.summary.trim().isEmpty &&
              lift.instructions.isEmpty)
            Text(
              'This is one of your custom lifts. Use the pencil on the Library row to add tags and muscle groups.',
              style: TextStyle(color: context.liftBig.muted, height: 1.35),
            ),
        ],
      ),
    );
  }
}

class _MuscleChip extends StatelessWidget {
  const _MuscleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: context.liftBig.primary,
        labelStyle: TextStyle(
          color: selected ? context.liftBig.foreground : context.liftBig.muted,
          fontWeight: FontWeight.w700,
        ),
        side: BorderSide(color: context.liftBig.border),
        backgroundColor: context.liftBig.card,
      ),
    );
  }
}
