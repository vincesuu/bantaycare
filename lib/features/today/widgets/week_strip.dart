import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../shared/formatters.dart';

class WeekStrip extends StatefulWidget {
  const WeekStrip({
    super.key,
    required this.selectedDate,
    required this.onToday,
    required this.taskDates,
    required this.onSelected,
  });
  final DateTime selectedDate;
  final VoidCallback onToday;
  final Set<DateTime> taskDates;
  final ValueChanged<DateTime> onSelected;

  @override
  State<WeekStrip> createState() => _WeekStripState();
}

class _WeekStripState extends State<WeekStrip> {
  final _scrollController = ScrollController();
  DateTime get selectedDate => widget.selectedDate;
  Set<DateTime> get taskDates => widget.taskDates;
  ValueChanged<DateTime> get onSelected => widget.onSelected;

  void _revealSelectedDay() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      // Keep the selected day visible when text scaling widens the week strip.
      final extent = _scrollController.position.maxScrollExtent;
      _scrollController.jumpTo((selectedDate.weekday - 1) / 6 * extent);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _revealSelectedDay();
  }

  @override
  void didUpdateWidget(WeekStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDate != selectedDate) _revealSelectedDay();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final monday = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day - selectedDate.weekday + 1,
    );
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              key: const ValueKey('select-activity-date'),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                foregroundColor: CareTokens.ink,
              ),
              onPressed: () async {
                final selected = await showDatePicker(
                  context: context,
                  initialDate: selectedDate,
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2200, 12, 31),
                  helpText: 'Choose activity date',
                );
                if (selected != null) onSelected(selected);
              },
              icon: const Icon(Icons.calendar_month_outlined, size: 18),
              label: Text(dateLabel(selectedDate)),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const ValueKey('previous-day'),
                  tooltip: 'Previous day',
                  onPressed: () => onSelected(
                    DateTime(
                      selectedDate.year,
                      selectedDate.month,
                      selectedDate.day - 1,
                    ),
                  ),
                  icon: const Icon(Icons.chevron_left, size: 20),
                ),
                Flexible(
                  child: TextButton(
                    key: const ValueKey('select-today'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    onPressed: widget.onToday,
                    child: const Text('Today'),
                  ),
                ),
                IconButton(
                  key: const ValueKey('next-day'),
                  tooltip: 'Next day',
                  onPressed: () => onSelected(
                    DateTime(
                      selectedDate.year,
                      selectedDate.month,
                      selectedDate.day + 1,
                    ),
                  ),
                  icon: const Icon(Icons.chevron_right, size: 20),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: 76 * scale.clamp(1, 3),
          child: SingleChildScrollView(
            controller: _scrollController,
            key: ValueKey('week-${dateKey(monday)}'),
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var day = 0; day < 7; day++) ...[
                  if (day > 0) const SizedBox(width: 2),
                  Builder(
                    builder: (context) {
                      final date = DateTime(
                        monday.year,
                        monday.month,
                        monday.day + day,
                      );
                      final selected = date == calendarDate(selectedDate);
                      const weekdays = [
                        'Mon',
                        'Tue',
                        'Wed',
                        'Thu',
                        'Fri',
                        'Sat',
                        'Sun',
                      ];
                      return Semantics(
                        button: true,
                        onTap: () => onSelected(date),
                        selected: selected,
                        label:
                            '${weekdays[day]}, ${dateLabel(date)}${taskDates.contains(date) ? ', has activities' : ', no activities'}',
                        child: ExcludeSemantics(
                          excluding: true,
                          child: SizedBox(
                            width: 48 * scale.clamp(1, 2),
                            child: Material(
                              color: selected
                                  ? CareTokens.deepTeal
                                  : CareTokens.surface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                                side: BorderSide(
                                  color: selected
                                      ? CareTokens.deepTeal
                                      : CareTokens.border,
                                ),
                              ),
                              child: InkWell(
                                key: ValueKey('day-${dateKey(date)}'),
                                borderRadius: BorderRadius.circular(24),
                                onTap: () => onSelected(date),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        weekdays[day],
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: selected
                                              ? Colors.white
                                              : CareTokens.deepTeal,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${date.day}',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: selected
                                              ? Colors.white
                                              : CareTokens.deepTeal,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Container(
                                        width: 4,
                                        height: 4,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: taskDates.contains(date)
                                              ? (selected
                                                    ? Colors.white
                                                    : CareTokens.teal)
                                              : Colors.transparent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
