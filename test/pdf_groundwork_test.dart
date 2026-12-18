import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:pdf/widgets.dart' as pw;
import 'package:projectsais/documents/document_format.dart';
import 'package:projectsais/documents/pdf/letterheads.dart';
import 'package:projectsais/documents/pdf/pdf_kit.dart';
import 'package:projectsais/documents/pdf/pdf_widgets.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:projectsais/services/supabase_storage_service.dart';
import 'package:projectsais/utils/save_file.dart';
import 'package:projectsais/widgets/document_preview.dart';
import 'package:projectsais/widgets/word_copy_menu.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('document format', () {
    test('names and types', () {
      expect(DocumentFormat.pdf.extension, 'pdf');
      expect(DocumentFormat.word.extension, 'docx');
      expect(kGeneratedFormat, DocumentFormat.pdf);
    });

    test('a file is sent under the type its name says', () {
      expect(
        SupabaseStorageService.contentTypeForFileName('a-b.pdf'),
        'application/pdf',
      );
      expect(
        SupabaseStorageService.contentTypeForFileName('A.DOCX'),
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
      expect(
        () => SupabaseStorageService.contentTypeForFileName('a.exe'),
        throwsArgumentError,
      );
      expect(
        () => SupabaseStorageService.contentTypeForFileName('noextension'),
        throwsArgumentError,
      );
    });
  });

  group('PdfKit', () {
    test('typed punctuation becomes plain', () {
      expect(
        PdfKit.clean('Juan’s “form” – 1…2 x'),
        'Juan\'s "form" - 1...2 x',
      );
      expect(PdfKit.clean('Señora Müller'), 'Señora Müller');
    });

    test('only characters outside Latin-1 need the fallback font', () {
      expect(PdfKit.needsFallbackFont('Peña, José — ‘ok’'), isFalse);
      expect(PdfKit.needsFallbackFont('₱ 2,000.00'), isTrue);
      expect(PdfKit.needsFallbackFont('Čapek'), isTrue);
    });

    test('a form with a letterhead and a ₱ sign is a PDF', () async {
      PdfKit.compress = false;
      addTearDown(() => PdfKit.compress = true);
      final theme = await PdfKit.theme(serif: true, texts: ['₱ 25.00']);
      expect(theme.defaultTextStyle.fontFallback, hasLength(1));
      const layout = PdfPageLayout(
        format: PdfKit.longBond,
        marginTop: 1.1,
        marginBottom: 1.1,
        marginLeft: 1,
        marginRight: 1,
        header: PdfStrip(PdfStrip.maroon, left: 0.89, top: 0.3, width: 6.5),
        footer: PdfStrip(PdfStrip.contact, left: 0.96, bottom: 0.6, width: 6.3),
      );
      final doc = PdfKit.document(title: 'Test');
      doc.addPage(
        pw.MultiPage(
          pageTheme: await layout.pageTheme(theme),
          build: (_) => [
            pw.Text('Rate ₱ 25.00'),
            PdfBits.checkItem(true, 'Checked'),
          ],
        ),
      );
      final bytes = await PdfKit.save(doc);
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
      final text = latin1.decode(bytes, allowInvalid: true);
      expect(text, matches(RegExp(r'/Type\s*/Page\b')));
      // The fallback font is carried for the peso sign.
      expect(text, contains('LiberationSans'));
    });

    test('a form with only Latin-1 text carries no font', () async {
      PdfKit.compress = false;
      addTearDown(() => PdfKit.compress = true);
      final theme = await PdfKit.theme(serif: false, texts: ['Peña']);
      expect(theme.defaultTextStyle.fontFallback, isEmpty);
      final doc = PdfKit.document(title: 'Test', theme: theme);
      doc.addPage(pw.Page(build: (_) => pw.Text('Peña')));
      final text = latin1.decode(await PdfKit.save(doc), allowInvalid: true);
      expect(text, isNot(contains('FontFile2')));
      expect(text, contains('Helvetica'));
    });

    test('the letterhead pictures are in the app', () {
      for (final asset in [
        PdfStrip.studentServices,
        PdfStrip.maroon,
        PdfStrip.maroonWide,
        PdfStrip.summary,
        PdfStrip.interview,
        PdfStrip.visionSans,
        PdfStrip.visionSerif,
        PdfStrip.visionSerifWide,
        PdfStrip.contact,
      ]) {
        expect(File(asset).existsSync(), isTrue, reason: asset);
      }
    });
  });

  test('the PDF preview\'s pdf.js is in web/ and kept for offline use', () {
    final worker = File('web/sais-sw.js').readAsStringSync();
    final glue = File('web/vendor/pdfjs/sais-pdf.js').readAsStringSync();
    for (final file in [
      'vendor/pdfjs/sais-pdf.js',
      'vendor/pdfjs/pdf-6.5.438.min.js',
      'vendor/pdfjs/pdf-6.5.438.worker.min.js',
    ]) {
      expect(File('web/$file').existsSync(), isTrue, reason: file);
      expect(worker, contains("'$file'"), reason: file);
      if (file != 'vendor/pdfjs/sais-pdf.js') {
        expect(glue, contains(file.split('/').last), reason: file);
      }
    }
    expect(File('web/vendor/pdfjs/LICENSE-pdfjs.txt').existsSync(), isTrue);
    // A long file can't use up a phone's memory.
    expect(glue, contains('MAX_PAGES = 20'));
    expect(glue, contains('MAX_RATIO = 2'));
    expect(glue, contains('Download the file to see the rest.'));
  });

  group('saving a file', () {
    tearDown(() => debugFileSaver = null);

    test('goes through the one saving step', () async {
      String? saved;
      debugFileSaver = (name, bytes) async {
        saved = name;
        return SaveOutcome.downloaded;
      };
      final outcome = await saveGeneratedFile(
        null,
        fileName: 'a.pdf',
        bytes: Uint8List.fromList([1]),
      );
      expect(outcome, SaveOutcome.downloaded);
      expect(saved, 'a.pdf');
    });

    test('a Word file on the app says to use the website', () async {
      // flutter test reports Android, where only a PDF can be handed to
      // the share sheet.
      final outcome = await saveGeneratedFile(
        null,
        fileName: 'a.docx',
        bytes: Uint8List.fromList([1]),
      );
      expect(outcome, SaveOutcome.unsupported);
    });
  });

  group('Word copies', () {
    tearDown(() => debugWordCopiesOnWeb = null);

    AppState withRole(String role) =>
        AppState(firestoreService: FirestoreService())
          ..currentUser = User(
            id: 'u1',
            name: 'Test Person',
            email: 't@example.com',
            role: role,
          );

    test('only the Head and the Admin, only on the website', () {
      debugWordCopiesOnWeb = true;
      expect(withRole('Head').canUseWordCopies, isTrue);
      expect(withRole('Admin').canUseWordCopies, isTrue);
      expect(withRole('Supervisor').canUseWordCopies, isFalse);
      expect(withRole('Student Assistant').canUseWordCopies, isFalse);
      expect(withRole('Student').canUseWordCopies, isFalse);
      debugWordCopiesOnWeb = false;
      expect(withRole('Head').canUseWordCopies, isFalse);
    });

    testWidgets('the preview offers the Word copy only when given one', (
      tester,
    ) async {
      var made = 0;
      Uint8List? got;
      debugFileSaver = (name, bytes) async {
        got = bytes;
        return SaveOutcome.downloaded;
      };
      addTearDown(() => debugFileSaver = null);
      Future<void> open({WordCopy? copy}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showDocumentPreview(
                    context,
                    fileName: 'contract.pdf',
                    wordCopy: copy,
                    loader: () async => Uint8List.fromList(
                      utf8.encode('%PDF-1.5\n%%EOF'),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      await open();
      expect(find.byType(WordCopyMenu), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await open(
        copy: WordCopy(() async {
          made++;
          return ApplicationDocument(
            id: 'd',
            applicationId: 'a',
            requirementName: 'Contract of Appointment',
            fileName: 'contract.docx',
            uploadedAt: '',
            bytes: Uint8List.fromList([7, 7]),
          );
        }, note: 'Made now from the current records'),
      );
      expect(find.byType(WordCopyMenu), findsOneWidget);
      await tester.tap(find.byType(WordCopyMenu));
      await tester.pumpAndSettle();
      expect(find.text(WordCopyMenu.label), findsOneWidget);
      expect(find.text('Made now from the current records'), findsOneWidget);
      await tester.tap(find.text(WordCopyMenu.label));
      await tester.pumpAndSettle();
      expect(made, 1);
      expect(got, [7, 7]);
    });

    testWidgets('a copy that can\'t be made says why', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WordCopyMenu(
              copy: WordCopy(
                () => throw StateError('every row needs a name.'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(WordCopyMenu));
      await tester.pumpAndSettle();
      await tester.tap(find.text(WordCopyMenu.label));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not make the Word copy: every row needs a name.'),
        findsOneWidget,
      );
    });

    test('only SAIS\'s own letter and contract get a Word copy', () {
      debugWordCopiesOnWeb = true;
      final state = withRole('Head');
      final app = Application(
        id: 'app1',
        announcementId: 'call1',
        announcementTitle: 'Hiring',
        applicantId: 's1',
        applicantName: 'Applicant Sample',
        appliedAt: '2026-08-01',
        status: Application.approved,
      );
      ApplicationDocument doc(String requirement, String file) =>
          ApplicationDocument(
            id: file,
            applicationId: app.id,
            requirementName: requirement,
            fileName: file,
            uploadedAt: '',
          );
      expect(
        state.wordCopyForApplicationDocument(
          app,
          doc('Endorsement Letter', 'endorsement-letter-applicant-1.pdf'),
        ),
        isNotNull,
      );
      expect(
        state.wordCopyForApplicationDocument(
          app,
          doc('Contract of Appointment', 'contract-of-appointment-a-1.pdf'),
        ),
        isNotNull,
      );
      // The student's own upload under the same requirement name.
      expect(
        state.wordCopyForApplicationDocument(
          app,
          doc('Endorsement Letter', 'my scanned letter.pdf'),
        ),
        isNull,
      );
      expect(
        state.wordCopyForApplicationDocument(
          app,
          doc('Endorsement Letter', 'contract-of-appointment-a-1.pdf'),
        ),
        isNull,
      );
    });

    test('a forwarded evaluation\'s copy is only ever its own', () {
      debugWordCopiesOnWeb = true;
      final state = withRole('Head');
      Evaluation evaluation(String id, String path) => Evaluation(
        id: id,
        studentId: 's1',
        studentName: 'Applicant Sample',
        office: 'Registrar',
        term: 'First Semester',
        periodCovered: '',
        dateOfRating: '',
        eligibleForRehire: true,
        ratings: const {},
        overallRating: 8,
        departmentHeadComments: '',
        supervisorId: 'sup1',
        supervisorName: 'Supervisor Sample',
        sentToHead: true,
        headAttachmentPath: path,
      );
      state.evaluations = [
        evaluation('e1', 'evaluations/e1.pdf'),
        evaluation('e2', 'evaluations/e2.pdf'),
      ];
      HeadForward forward(String id, {String? path}) => HeadForward(
        id: id,
        type: 'evaluation',
        studentId: 's1',
        studentName: 'Applicant Sample',
        title: 'Performance Evaluation',
        fileName: 'evaluation.pdf',
        storagePath: path,
        sentByName: 'Supervisor Sample',
        sentAt: '',
      );
      expect(state.wordCopyForForward(forward('evaluation_e2')), isNotNull);
      expect(
        state.wordCopyForForward(
          forward('old-forward', path: 'evaluations/e1.pdf'),
        ),
        isNotNull,
      );
      // Another term's evaluation of the same student is never offered.
      expect(state.wordCopyForForward(forward('evaluation_e9')), isNull);
    });
  });
}
