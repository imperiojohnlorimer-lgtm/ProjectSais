import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_state.dart';
import '../models/models.dart';
import '../models/recurring_schedule.dart';
import '../theme/app_theme.dart';
import 'shared_widgets.dart';

/// Opens the Office hours editor for [office]: its hours for every day of
/// the week, or one student assistant's own (from the "Whose hours" list,
/// [assistantId] to start on one). Full screen on a phone. Returns whether
/// anything was saved.
Future<bool> showOfficeHoursEditor(
  BuildContext context,
  Office office, {
  String assistantId = '',
}) async {
  final narrow = MediaQuery.sizeOf(context).width < 600;
  final editor = OfficeHoursEditor(office: office, assistantId: assistantId);
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => narrow
        ? Dialog.fullscreen(child: editor)
        : Dialog(
            insetPadding: const EdgeInsets.all(24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640, maxHeight: 820),
              child: editor,
            ),
          ),
  );
  return saved == true;
}

/// What a day row is set to.
enum _DayMode { off, one, two, office }

class _Day {
  _DayMode mode;
  HoursBlock first;
  HoursBlock second;

  _Day(this.mode, this.first, this.second);

  factory _Day.from(List<HoursBlock>? blocks) {
    if (blocks == null) {
      return _Day(
        _DayMode.office,
        defaultHoursBlocks[0],
        defaultHoursBlocks[1],
      );
    }
    return switch (blocks.length) {
      0 => _Day(_DayMode.off, defaultHoursBlocks[0], defaultHoursBlocks[1]),
      1 => _Day(_DayMode.one, blocks[0], _after(blocks[0])),
      _ => _Day(_DayMode.two, blocks[0], blocks[1]),
    };
  }

  /// A second stretch that fits after [first], for when one is added.
  static HoursBlock _after(HoursBlock first) {
    final start = first.end + 60 > 1380 ? 1380 : first.end + 60;
    final end = start + 120 > lastMinuteOfDay ? lastMinuteOfDay : start + 120;
    return HoursBlock(start, end);
  }

  /// The blocks saved for this day, or null for "same as the office".
  List<HoursBlock>? get blocks => switch (mode) {
    _DayMode.off => const [],
    _DayMode.one => [first],
    _DayMode.two => [first, second],
    _DayMode.office => null,
  };

  _Day copy() => _Day(mode, first, second);
}

class OfficeHoursEditor extends StatefulWidget {
  final Office office;
  final String assistantId;

  const OfficeHoursEditor({
    super.key,
    required this.office,
    this.assistantId = '',
  });

  @override
  State<OfficeHoursEditor> createState() => _OfficeHoursEditorState();
}

class _OfficeHoursEditorState extends State<OfficeHoursEditor> {
  late String _whose = widget.assistantId;
  late List<_Day> _days;
  bool _saving = false;
  bool _savedAny = false;
  String? _error;

  /// Each assistant's classes over the next week, by account id, once read
  /// (null while reading or when it couldn't be read).
  final Map<String, List<RecurringScheduleRule>?> _classes = {};

  @override
  void initState() {
    super.initState();
    _load();
    _readClasses();
  }

  AppState get _state => context.read<AppState>();

  /// The assistants listed on the office by id, with a name to show.
  List<({String id, String name})> get _assistants {
    final office = widget.office;
    final state = _state;
    return [
      for (var i = 0; i < office.assistantIds.length; i++)
        if (office.assistantIds[i].isNotEmpty)
          (
            id: office.assistantIds[i],
            name:
                state.users
                    .where((u) => u.id == office.assistantIds[i])
                    .firstOrNull
                    ?.name ??
                (i < office.assistantNames.length
                    ? office.assistantNames[i]
                    : 'Student assistant'),
          ),
    ];
  }

  /// Fills the rows from what is saved for [_whose].
  void _load() {
    final state = _state;
    final saved = _whose.isEmpty
        ? state.hoursOfOffice(widget.office.id)
        : state.ownHoursOf(widget.office.id, _whose);
    _days = [
      for (var d = 1; d <= 7; d++)
        _whose.isEmpty
            ? _Day.from(saved?.blocksOn(d) ?? defaultHoursBlocks)
            : _Day.from(saved?.blocksOn(d)),
    ];
    _error = null;
  }

  Future<void> _readClasses() async {
    final state = _state;
    for (final a in _assistants) {
      final classes = await state.upcomingClassesOf(a.id);
      if (!mounted) return;
      setState(() => _classes[a.id] = classes);
    }
  }

  /// The office's blocks on [weekday] (saved, or the default).
  List<HoursBlock> _officeBlocks(int weekday) =>
      _state.hoursOfOffice(widget.office.id)?.blocksOn(weekday) ??
      defaultHoursBlocks;

  /// The classes that would fall in these hours, as warnings.
  List<String> get _clashes {
    final state = _state;
    final out = <String>[];
    for (final a in _assistants) {
      if (_whose.isNotEmpty && a.id != _whose) continue;
      final subjects = _classes[a.id];
      if (subjects == null || subjects.isEmpty) continue;
      final own = state.ownHoursOf(widget.office.id, a.id);
      final days = <int, List<HoursBlock>>{};
      for (var d = 1; d <= 7; d++) {
        final row = _days[d - 1].blocks;
        if (_whose.isEmpty) {
          // A day this assistant has their own hours doesn't follow these.
          if (own?.blocksOn(d) != null) continue;
          days[d] = row ?? const [];
        } else {
          days[d] = row ?? _officeBlocks(d);
        }
      }
      for (final clash in classClashes(days, [
        (name: a.name, subjects: subjects),
      ])) {
        out.add(clash.message);
      }
    }
    return out;
  }

  Future<void> _pickTime(int day, bool second, bool start) async {
    final row = _days[day];
    final block = second ? row.second : row.first;
    final minutes = start ? block.start : block.end;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      helpText: start ? 'STARTS AT' : 'ENDS AT',
    );
    if (picked == null || !mounted) return;
    final value = picked.hour * 60 + picked.minute;
    final changed = start
        ? HoursBlock(value, block.end)
        : HoursBlock(block.start, value);
    setState(() {
      if (second) {
        row.second = changed;
      } else {
        row.first = changed;
      }
      _error = null;
    });
  }

  void _copyMonday() {
    setState(() {
      for (var d = 1; d <= 4; d++) {
        _days[d] = _days[0].copy();
      }
      _error = null;
    });
  }

  /// The first problem with the rows, or null.
  String? get _problem {
    for (var d = 0; d < 7; d++) {
      final blocks = _days[d].blocks;
      if (blocks == null) continue;
      final problem = blocksProblem(blocks);
      if (problem != null) return '${weekdayNames[d]}: $problem';
    }
    return null;
  }

  String get _whoseName => _whose.isEmpty
      ? widget.office.name
      : _assistants.where((a) => a.id == _whose).firstOrNull?.name ??
            'this student assistant';

  Future<void> _save() async {
    final problem = _problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final told = _whose.isEmpty
        ? "The office's student assistants"
        : _whoseName;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Save these hours?'),
        content: Text(
          '$told will be told. The new hours apply from the next clock-in: '
          'anyone clocked in now keeps the hours they started with.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final days = <int, List<HoursBlock>>{
      for (var d = 1; d <= 7; d++) d: ?_days[d - 1].blocks,
    };
    setState(() => _saving = true);
    final result = await _state.saveOfficeHours(
      widget.office,
      days,
      assistantId: _whose,
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = result;
      if (result == null) _savedAny = true;
    });
    if (result == null) Navigator.pop(context, true);
  }

  Future<void> _clear() async {
    final own = _whose.isNotEmpty;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(own ? 'Remove their own hours?' : 'Use the default hours?'),
        content: Text(
          own
              ? '$_whoseName will follow the office\'s hours again, from '
                    'their next clock-in.'
              : '${widget.office.name} goes back to 7:30 AM–12:00 PM and '
                    '12:30 PM–5:00 PM every day, from the next clock-in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(own ? 'Remove' : 'Use default'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    final result = await _state.clearOfficeHours(
      widget.office,
      assistantId: _whose,
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = result;
      if (result == null) {
        _savedAny = true;
        _load();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final assistants = _assistants;
    final hasSaved = _whose.isEmpty
        ? state.hoursOfOffice(widget.office.id) != null
        : state.ownHoursOf(widget.office.id, _whose) != null;
    final clashes = _clashes;

    return Material(
      color: Colors.white,
      child: Column(
        children: [
          LightDialogHeader(
            icon: Icons.schedule_rounded,
            title: 'Office hours',
            subtitle: widget.office.name,
            onClose: _saving ? null : () => Navigator.pop(context, _savedAny),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              children: [
                const Text(
                  'WHOSE HOURS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.slate500,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  key: const ValueKey('whose-hours'),
                  initialValue: _whose,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('The office (everyone)'),
                    ),
                    for (final a in assistants)
                      DropdownMenuItem(
                        value: a.id,
                        child: Text(
                          state.ownHoursOf(widget.office.id, a.id) == null
                              ? a.name
                              : '${a.name} (own hours)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() {
                          _whose = value ?? '';
                          _load();
                        }),
                ),
                const SizedBox(height: 8),
                Text(
                  _whose.isEmpty
                      ? 'Student assistants clock in from 15 minutes before '
                            'a stretch starts; pay runs from its start to its '
                            'end, and a clock-out counts until 15 minutes '
                            'after. Up to two stretches a day.'
                      : 'Days set to "Same as office" follow the office\'s '
                            'hours. Use this for an assistant who works other '
                            'hours, such as nights.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.slate500,
                  ),
                ),
                const SizedBox(height: 14),
                for (var d = 0; d < 7; d++) _dayRow(d),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _copyMonday,
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: const Text('Copy Monday to Tue–Fri'),
                    ),
                    if (hasSaved)
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _clear,
                        icon: const Icon(Icons.restart_alt_rounded, size: 15),
                        label: Text(
                          _whose.isEmpty
                              ? 'Use default hours'
                              : 'Remove own hours',
                        ),
                      ),
                  ],
                ),
                if (clashes.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.amber500.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppTheme.amber500.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Classes during these hours',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final line in clashes)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              line,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        const SizedBox(height: 4),
                        const Text(
                          "You can still save: they can't clock in during "
                          'class, and pay stops when a class starts.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.slate500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.red500.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.red500,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.pop(context, _savedAny),
                  child: const Text('Close'),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded, size: 16),
                  label: Text(_saving ? 'Saving…' : 'Save hours'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.maroon,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dayRow(int d) {
    final row = _days[d];
    final own = _whose.isNotEmpty;
    final modes = [
      if (own) _DayMode.office,
      _DayMode.off,
      _DayMode.one,
      _DayMode.two,
    ];
    String modeLabel(_DayMode mode) => switch (mode) {
      _DayMode.office => 'Same as office',
      _DayMode.off => 'Day off',
      _DayMode.one => 'One stretch',
      _DayMode.two => 'Two stretches',
    };

    Widget timeButton(bool second, bool start) {
      final block = second ? row.second : row.first;
      final minutes = start ? block.start : block.end;
      return OutlinedButton(
        key: ValueKey('day$d-${second ? 2 : 1}-${start ? 'start' : 'end'}'),
        onPressed: _saving ? null : () => _pickTime(d, second, start),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: const Size(0, 34),
        ),
        child: Text(minutesLabel(minutes)),
      );
    }

    Widget stretch(bool second) => Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        timeButton(second, true),
        const Text('to'),
        timeButton(second, false),
      ],
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: AppTheme.slate200),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  weekdayNames[d],
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              DropdownButton<_DayMode>(
                key: ValueKey('day$d-mode'),
                value: row.mode,
                isDense: true,
                underline: const SizedBox.shrink(),
                items: [
                  for (final mode in modes)
                    DropdownMenuItem(value: mode, child: Text(modeLabel(mode))),
                ],
                onChanged: _saving
                    ? null
                    : (mode) => setState(() {
                        if (mode != null) row.mode = mode;
                        _error = null;
                      }),
              ),
            ],
          ),
          if (row.mode == _DayMode.office)
            Text(
              hoursSummary(_officeBlocks(d + 1)),
              style: const TextStyle(fontSize: 12, color: AppTheme.slate500),
            ),
          if (row.mode == _DayMode.one || row.mode == _DayMode.two) ...[
            const SizedBox(height: 6),
            stretch(false),
          ],
          if (row.mode == _DayMode.two) ...[
            const SizedBox(height: 6),
            stretch(true),
          ],
        ],
      ),
    );
  }
}

/// An office's hours for the week in short lines, how many of its Student
/// Assistants have their own, and an Edit button for those who may change
/// them (the Head's Offices cards).
class OfficeHoursSummary extends StatelessWidget {
  final Office office;

  const OfficeHoursSummary({super.key, required this.office});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final saved = state.hoursOfOffice(office.id);
    final lines = weekSummary(
      (day) => saved?.blocksOn(day) ?? defaultHoursBlocks,
    );
    final own = state.officeHours
        .where((h) => h.officeId == office.id && h.isOwn)
        .where((h) => office.assistantIds.contains(h.assistantId))
        .length;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppTheme.slate50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.slate200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.schedule_rounded,
              size: 17,
              color: AppTheme.slate500,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  saved == null ? 'Office hours (default)' : 'Office hours',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.slate700,
                  ),
                ),
                const SizedBox(height: 2),
                for (final line in lines)
                  Text(
                    line,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.slate600,
                    ),
                  ),
                if (own > 0)
                  Text(
                    own == 1
                        ? '1 student assistant has their own hours.'
                        : '$own student assistants have their own hours.',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.slate500,
                    ),
                  ),
              ],
            ),
          ),
          if (state.mayEditHours(office))
            TextButton.icon(
              key: ValueKey('edit-hours-${office.id}'),
              onPressed: () => showOfficeHoursEditor(context, office),
              icon: const Icon(Icons.edit_calendar_rounded, size: 15),
              label: const Text('Edit'),
            ),
        ],
      ),
    );
  }
}
