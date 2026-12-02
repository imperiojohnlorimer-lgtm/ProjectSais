// A student carrying more than 15 units this term can't apply. A subject
// meeting on several days counts once, and the Application Form's units box
// is linked to the class schedule's total.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/widgets/application_form_dialog.dart';
import 'package:projectsais/widgets/class_schedule_editor.dart';

ClassMeetingRow _row(String title, int weekday, {String units = ''}) =>
    ClassMeetingRow(
      title: title,
      weekday: weekday,
      start: const TimeOfDay(hour: 8, minute: 0),
      end: const TimeOfDay(hour: 9, minute: 0),
      units: units,
    );

/// Six 3-unit subjects, IT 401 meeting twice: 18 units.
List<ClassMeetingRow> _eighteen() => [
  _row('IT 401', 1, units: '3'),
  _row('it 401', 3),
  _row('IT 402', 2, units: '3'),
  _row('IT 403', 2, units: '3'),
  _row('IT 404', 4, units: '3'),
  _row('IT 405', 5, units: '3'),
  _row('GE 6', 6, units: '3'),
];

void main() {
  group('units this term', () {
    test('each subject counts once, whatever its case', () {
      final units = classRowUnits(_eighteen());
      expect(units.total, 18);
      expect(units.missing, isEmpty);
    });

    test('subjects with no units, or not a number, are named', () {
      final units = classRowUnits([
        _row('IT 401', 1, units: '3'),
        _row('IT 402', 2),
        _row('IT 403', 3, units: 'three'),
        _row('IT 404', 4, units: '20'),
      ]);
      expect(units.total, 3);
      expect(units.missing, ['IT 402']);
      expect(units.invalid, ['IT 403', 'IT 404']);
    });

    test('labels', () {
      expect(unitsLabel(15), '15');
      expect(unitsLabel(16.5), '16.5');
    });
  });

  group('who may apply', () {
    test('15 units may apply', () {
      expect(
        applicationUnitsProblem([
          for (var i = 0; i < 5; i++) _row('Subject $i', 1, units: '3'),
        ]),
        isNull,
      );
    });

    test('more than 15 may not', () {
      expect(
        applicationUnitsProblem(_eighteen()),
        'Your class schedule adds up to 18 units this term. Students '
        "carrying more than 15 units can't apply.",
      );
      expect(
        applicationUnitsProblem([
          for (var i = 0; i < 5; i++) _row('Subject $i', 1, units: '3'),
          _row('PE 1', 6, units: '0.5'),
        ]),
        contains('15.5 units'),
      );
    });

    test('every subject needs its units', () {
      expect(
        applicationUnitsProblem([_row('IT 401', 1)]),
        'Add the units for IT 401 on your class schedule.',
      );
      expect(
        applicationUnitsProblem([_row('IT 401', 1, units: 'x')]),
        'The units for IT 401 must be a number from 0.5 to 12.',
      );
    });

    test('saved subjects count the same way (the Head\'s card)', () {
      final units = classRuleUnits(
        classSubjectRules(
          rows: _eighteen(),
          ownerName: 'Sam',
          academicYear: null,
          idPrefix: 's',
        ),
      );
      expect(units.total, 18);
    });

    test('the Application Form takes a decimal total', () {
      const form = ApplicationFormData(remainingUnits: '16.5');
      expect(
        form.problems().where((p) => p.contains('remaining units')),
        isEmpty,
      );
    });
  });

  testWidgets('read-only classes ask the units once per subject, with the '
      'total', (tester) async {
    final controller = ClassScheduleController(
      rows: _eighteen().map((r) => r..units = '').toList(),
      fileName: 'schedule.png',
      filePath: 'schedules/sam/schedule.png',
    );
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ClassScheduleEditor(
              controller: controller,
              ownerId: 'sam',
              readOnly: true,
              askUnits: true,
              reader: (_, _) async =>
                  const ScheduleReadResult(ok: true, meetings: []),
            ),
          ),
        ),
      ),
    );
    expect(find.text('UNITS PER SUBJECT'), findsOneWidget);
    // IT 401 meets twice but is asked once.
    expect(find.byKey(const ValueKey('units-it 401')), findsOneWidget);
    expect(find.textContaining('6 subjects still to fill in'), findsOneWidget);

    for (final key in ['it 401', 'it 402', 'it 403', 'it 404', 'it 405']) {
      await tester.enterText(find.byKey(ValueKey('units-$key')), '3');
    }
    await tester.pump();
    expect(
      find.textContaining(
        'Total so far: 15 units (1 subject still to fill in)',
      ),
      findsOneWidget,
    );
    // Both IT 401 rows have it.
    expect(controller.rows.take(2).map((r) => r.units), ['3', '3']);

    await tester.enterText(find.byKey(const ValueKey('units-ge 6')), '3');
    await tester.pump();
    expect(
      find.text("Total: 18 units this term. More than 15, so you can't apply."),
      findsOneWidget,
    );
  });

  testWidgets('the Application Form shows the schedule\'s units, read-only', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ApplicationFormDialog(
            user: User(
              id: 'sam',
              name: 'Sam Student',
              email: 'sam@x.ph',
              role: 'Student',
            ),
            academicYear: '2026-2027',
            semester: '1st Semester',
            unitsFromSchedule: true,
            scheduleUnits: '15',
            initialData: const ApplicationFormData(remainingUnits: '99'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Remaining Units Including This Term *'),
    );
    expect(field.controller!.text, '15');
    expect(field.readOnly, isTrue);
    expect(find.text('From your class schedule.'), findsOneWidget);
  });
}
