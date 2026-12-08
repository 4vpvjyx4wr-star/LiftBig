import 'package:flutter/material.dart';

import '../catalog/custom_library.dart';
import '../catalog/liftbig_catalog.dart';
import '../journal/journal_repository.dart';
import '../theme.dart';
import 'keyboard_dismiss.dart';
import 'lift_type_icon.dart';
import 'liftbig_sheet.dart';

Future<LibraryLift?> showEditCustomLiftSheet(
  BuildContext context, {
  required JournalRepository journal,
  required LiftBigCatalog catalog,
  LibraryLift? initial,
}) {
  return showLiftBigSheet<LibraryLift>(
    context,
    builder: (context) => SizedBox(
      height: liftBigPreferredHeight(context, 0.9),
      child: _EditCustomLiftSheet(
        journal: journal,
        catalog: catalog,
        initial: initial,
      ),
    ),
  );
}

class _EditCustomLiftSheet extends StatefulWidget {
  const _EditCustomLiftSheet({
    required this.journal,
    required this.catalog,
    this.initial,
  });

  final JournalRepository journal;
  final LiftBigCatalog catalog;
  final LibraryLift? initial;

  @override
  State<_EditCustomLiftSheet> createState() => _EditCustomLiftSheetState();
}

class _EditCustomLiftSheetState extends State<_EditCustomLiftSheet> {
  late final TextEditingController _name;
  late final TextEditingController _summary;
  late final TextEditingController _instructions;
  late final TextEditingController _tips;
  late final TextEditingController _cues;
  late final TextEditingController _tutorialUrl;
  late final Set<String> _muscles;
  late final Set<String> _tags;
  late String _equipment;
  late bool _isCardio;
  late String _iconKey;
  var _saving = false;
  var _deleting = false;

  @override
  void initState() {
    super.initState();
    final lift = widget.initial;
    _name = TextEditingController(text: lift?.name ?? '');
    _summary = TextEditingController(text: lift?.summary ?? '');
    _instructions = TextEditingController(
      text: coachingTextFromLines(lift?.instructions ?? const []),
    );
    _tips = TextEditingController(
      text: coachingTextFromLines(lift?.tips ?? const []),
    );
    _cues = TextEditingController(
      text: coachingTextFromLines(lift?.cues ?? const []),
    );
    _tutorialUrl = TextEditingController(text: lift?.tutorialUrl ?? '');
    _muscles = {...?lift?.muscleGroups};
    _tags = {...?lift?.tags};
    _equipment = lift?.equipment ?? '';
    _isCardio = lift?.isCardio ?? false;
    final icon = lift?.iconKey?.trim();
    _iconKey = (icon == null || icon.isEmpty) ? 'custom' : icon;
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _summary.dispose();
    _instructions.dispose();
    _tips.dispose();
    _cues.dispose();
    _tutorialUrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving || _deleting) return;
    setState(() => _saving = true);
    try {
      final saved = await widget.journal.saveCustomLift(
        id: widget.initial?.id,
        name: name,
        muscleGroups: _muscles.toList()..sort(),
        tags: _tags.toList()..sort(),
        equipment: _equipment,
        summary: _summary.text.trim(),
        isCardio: _isCardio,
        iconKey: _iconKey,
        instructions: coachingLinesFromText(_instructions.text),
        tips: coachingLinesFromText(_tips.text),
        cues: coachingLinesFromText(_cues.text),
        tutorialUrl: _tutorialUrl.text.trim(),
      );
      if (mounted) Navigator.pop(context, saved);
    } catch (error) {
      if (!mounted) return;
      showLiftBigNotice(context, '$error');
      setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final id = widget.initial?.id.trim();
    if (id == null || id.isEmpty || _saving || _deleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete custom lift?'),
        content: Text(
          'Remove "${widget.initial?.name ?? 'this lift'}" from your library? '
          'Past workouts that used it will keep their logged sets.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await widget.journal.deleteCustomLift(id);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      showLiftBigNotice(context, '$error');
      setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final equipmentOptions = [
      ...widget.catalog.equipmentTypes,
      if (_equipment.isNotEmpty &&
          !widget.catalog.equipmentTypes.contains(_equipment))
        _equipment,
    ];
    final editing = widget.initial != null;

    return KeyboardDismiss(
      fill: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            editing ? 'Edit custom lift' : 'Add custom lift',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Tags and muscles decide where this lift shows up in Library filters. '
            'Tips, cues, and a YouTube tutorial are optional.',
            style: TextStyle(color: colors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Name',
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _summary,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Summary (optional)',
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _instructions,
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Instructions (optional, one step per line)',
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _cues,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Cues (optional, one per line)',
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _tips,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Tips (optional, one per line)',
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _tutorialUrl,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'YouTube tutorial URL (optional)',
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Icon',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final key in libraryIconKeys)
                ChoiceChip(
                  avatar: LiftTypeGlyph(iconKey: key, size: 18),
                  label: Text(libraryIconLabel(key)),
                  selected: _iconKey == key,
                  onSelected: (_) => setState(() => _iconKey = key),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Equipment',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final type in equipmentOptions)
                ChoiceChip(
                  label: Text(type),
                  selected: _equipment == type,
                  onSelected: (_) => setState(() {
                    _equipment = _equipment == type ? '' : type;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Muscle groups',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in muscleGroupLabels.entries)
                FilterChip(
                  label: Text(entry.value),
                  selected: _muscles.contains(entry.key),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _muscles.add(entry.key);
                    } else {
                      _muscles.remove(entry.key);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Tags',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in libraryFilterTags)
                FilterChip(
                  label: Text(tag),
                  selected: _tags.contains(tag),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _tags.add(tag);
                    } else {
                      _tags.remove(tag);
                    }
                  }),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Cardio',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            value: _isCardio,
            activeThumbColor: colors.primary,
            onChanged: (value) => setState(() => _isCardio = value),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _name.text.trim().isEmpty || _saving || _deleting
                ? null
                : _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: Text(_saving ? 'Saving…' : 'Save lift'),
          ),
          if (editing) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _saving || _deleting ? null : _delete,
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.primary,
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(_deleting ? 'Deleting…' : 'Delete custom lift'),
            ),
          ],
        ],
      ),
    );
  }
}
