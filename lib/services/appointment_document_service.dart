import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../documents/document_format.dart';
import '../documents/fields/contract_fields.dart';
import '../documents/fields/endorsement_letter_fields.dart';
import '../documents/pdf/contract_pdf.dart';
import '../documents/pdf/endorsement_letter_pdf.dart';
import '../models/models.dart';

/// Generates the Contract of Appointment and the Endorsement Letter: as a
/// PDF ([kGeneratedFormat]) drawn like the university's Word templates, or,
/// for the Head's "Word copy (for corrections)", by filling in the *actual*
/// university-provided .docx template
/// (assets/templates/contract_of_appointment_template.docx), which keeps the
/// letterhead, logo, footer, fonts and styling exactly as designed in Word.
class AppointmentDocumentService {
  const AppointmentDocumentService();

  static const String _templateAssetPath =
      'assets/templates/contract_of_appointment_template.docx';

  Future<ApplicationDocument> generateContractOfAppointment({
    required Application application,
    required User applicant,
    required String officeName,
    required String supervisorName,
    required String supervisorRole,
    required String startDate,
    required String endDate,
    DocumentFormat format = kGeneratedFormat,
  }) async {
    final fields = ContractFields(
      studentName: applicant.name,
      officeCollege: (applicant.department ?? '').trim().isEmpty
          ? officeName
          : '$officeName (${applicant.department!.trim()})',
      startDate: startDate,
      endDate: endDate,
      // Printed name is known at generation time; the date is left blank
      // for the actual signing date since it isn't known yet.
      studentSignedName: applicant.name,
      supervisorSignedName: supervisorName,
    );

    final Uint8List docBytes;
    if (format == DocumentFormat.pdf) {
      docBytes = await ContractPdf.build(fields);
    } else {
      final templateBytes = (await rootBundle.load(_templateAssetPath))
          .buffer
          .asUint8List();
      docBytes = _fillTemplate(templateBytes, fields.wordReplacements);
    }

    final timestamp = DateTime.now().toUtc().toIso8601String();
    return ApplicationDocument(
      id: 'doc_${DateTime.now().microsecondsSinceEpoch}',
      applicationId: application.id,
      requirementName: 'Contract of Appointment',
      fileName:
          'contract-of-appointment-${application.applicantName.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').toLowerCase()}-${timestamp.replaceAll(RegExp(r'[^0-9]'), '')}.${format.extension}',
      uploadedAt: DateTime.now().toIso8601String(),
      description: 'System-generated Contract of Appointment',
      fileSize: docBytes.lengthInBytes / (1024 * 1024),
      bytes: docBytes,
      storagePath: null,
      downloadUrl: null,
    );
  }

  /// Removes Word proofing/bookmark markers (grammar/spell-check adds these
  /// when a template is opened and saved in Word) and merges consecutive
  /// runs that share identical formatting back into one run/text node.
  /// Word's spell-checker can split a placeholder like {{TOKEN}} across two
  /// separate <w:t> runs, which breaks plain string substitution — this
  /// puts split tokens back together first so replacement still works even
  /// if someone has opened and re-saved the template in Word.
  String _normalizeRuns(String xml) {
    var normalized = xml
        .replaceAll(RegExp(r'<w:proofErr[^>]*/>'), '')
        .replaceAll(RegExp(r'<w:bookmarkStart[^>]*/>'), '')
        .replaceAll(RegExp(r'<w:bookmarkEnd[^>]*/>'), '');

    final pairPattern = RegExp(
      r'<w:r(?: [^>]*)?><w:rPr>(.*?)</w:rPr><w:t([^>]*)>([^<]*)</w:t></w:r>'
      r'<w:r(?: [^>]*)?><w:rPr>(.*?)</w:rPr><w:t([^>]*)>([^<]*)</w:t></w:r>',
    );

    // Repeat until stable: merging can create new adjacent same-format
    // pairs when three or more runs in a row were split.
    for (var i = 0; i < 10; i++) {
      var changed = false;
      final merged = normalized.replaceAllMapped(pairPattern, (match) {
        final rpr1 = match.group(1)!;
        final text1 = match.group(3)!;
        final rpr2 = match.group(4)!;
        final text2 = match.group(6)!;
        if (rpr1 != rpr2) return match.group(0)!;
        changed = true;
        return '<w:r><w:rPr>$rpr1</w:rPr>'
            '<w:t xml:space="preserve">$text1$text2</w:t></w:r>';
      });
      normalized = merged;
      if (!changed) break;
    }

    return normalized;
  }

  /// Opens the template .docx as a zip, does a straight text substitution
  /// inside word/document.xml, and re-zips. Values are XML-escaped first
  /// so names/offices containing &, <, >, quotes don't corrupt the XML.
  Uint8List _fillTemplate(
    Uint8List templateBytes,
    Map<String, String> replacements,
  ) {
    final archive = ZipDecoder().decodeBytes(templateBytes);
    final outArchive = Archive();

    for (final file in archive) {
      if (!file.isFile) continue;

      if (file.name == 'word/document.xml') {
        var xml = utf8.decode(file.content as List<int>);
        xml = _normalizeRuns(xml);
        replacements.forEach((token, value) {
          xml = xml.replaceAll(token, _escapeXml(value));
        });
        final bytes = utf8.encode(xml);
        outArchive.addFile(ArchiveFile(file.name, bytes.length, bytes));
      } else {
        outArchive.addFile(
          ArchiveFile(file.name, file.content.length, file.content as List<int>),
        );
      }
    }

    final encoded = ZipEncoder().encode(outArchive);
    return Uint8List.fromList(encoded);
  }

  // ---------------------------------------------------------------------
  // Endorsement Letter — now template-based too, same trick as the contract.
  // Extra fields (studentId, courseProgram, yearLevel, contactNumber,
  // scheduleAvailability, validity dates) aren't on User/Application yet,
  // so they're optional params here with placeholder fallbacks. Wire real
  // values in once those fields exist on your models.
  // ---------------------------------------------------------------------

  static const String _endorsementTemplateAssetPath =
      'assets/templates/endorsement_letter_template.docx';

  Future<ApplicationDocument> generateEndorsementLetter({
    required Application application,
    required User applicant,
    required String supervisorName,
    required String officeName,
    required String campusName,
    String? studentId,
    String? courseProgram,
    String? yearLevel,
    String? contactNumber,
    String? scheduleAvailability,
    String? validityStart,
    String? validityEnd,
    // e.g. "1st Semester/ A.Y. 2026-2027", under the letter's title.
    String? termLabel,
    DateTime? dateOfEndorsement,
    // "Endorsed By" block — sourced from the admin account generating the
    // document, not hardcoded. Falls back to sensible placeholders/defaults
    // if the admin profile is missing a field.
    String? endorsedByName,
    String? endorsedByContact,
    String? endorsedByEmail,
    DocumentFormat format = kGeneratedFormat,
  }) async {
    final date = dateOfEndorsement ?? DateTime.now();
    final formattedDate =
        '${_monthName(date.month)} ${date.day.toString().padLeft(2, '0')}, ${date.year}';

    final fields = EndorsementLetterFields(
      dateOfEndorsement: formattedDate,
      officeDept: officeName,
      immediateSupervisor: supervisorName,
      studentFullName: applicant.name,
      studentId: _filled([studentId, applicant.studentId]),
      courseProgram: _filled([courseProgram, applicant.courseProgram]),
      yearLevel: _filled([yearLevel, applicant.yearLevel]),
      contactNumber: _filled([contactNumber, applicant.phone]),
      emailAddress: _filled([applicant.email]),
      scheduleAvailability: _filled([
        scheduleAvailability,
        'See Attached Class Schedule',
      ]),
      validityStart: _filled([validityStart]),
      validityEnd: _filled([validityEnd]),
      termLabel: _filled([termLabel]),
      endorsedByName: _filled([endorsedByName]),
      endorsedByPosition: 'Head of Student Assistantship',
      endorsedByContact: _filled([endorsedByContact]),
      endorsedByEmail: _filled([endorsedByEmail]),
    );

    final Uint8List docBytes;
    if (format == DocumentFormat.pdf) {
      docBytes = await EndorsementLetterPdf.build(fields);
    } else {
      final templateBytes = (await rootBundle.load(
        _endorsementTemplateAssetPath,
      )).buffer.asUint8List();
      docBytes = _fillTemplateGeneric(templateBytes, fields.wordReplacements);
    }
    final timestamp = DateTime.now().toUtc().toIso8601String();
    return ApplicationDocument(
      id: 'doc_${DateTime.now().microsecondsSinceEpoch}',
      applicationId: application.id,
      requirementName: 'Endorsement Letter',
      fileName:
          'endorsement-letter-${application.applicantName.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').toLowerCase()}-${timestamp.replaceAll(RegExp(r'[^0-9]'), '')}.${format.extension}',
      uploadedAt: DateTime.now().toIso8601String(),
      description: 'System-generated Endorsement Letter',
      fileSize: docBytes.lengthInBytes / (1024 * 1024),
      bytes: docBytes,
      storagePath: null,
      downloadUrl: null,
    );
  }

  /// The first of [values] that isn't blank, else a line to write on.
  static String _filled(List<String?> values) {
    for (final value in values) {
      final text = value?.trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '____________';
  }

  String _monthName(int month) {
    const names = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return names[month - 1];
  }

  /// Human-readable date like "August 30, 2026" — used for both the
  /// endorsement letter's date and the contract's start date, so a raw
  /// DateTime.now().toString() never leaks into a generated document.
  static String formatDate(DateTime date) {
    const names = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return '${names[date.month - 1]} ${date.day.toString().padLeft(2, '0')}, ${date.year}';
  }

  /// A saved yyyy-MM-dd date (or ISO time) as [formatDate] prints it;
  /// anything else, or a blank, as saved.
  static String formatSavedDate(String value) {
    final text = value.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(text)) return text;
    final date = DateTime.tryParse(text.substring(0, 10));
    return date == null ? text : formatDate(date);
  }

  /// Same substitution logic as _fillTemplate, factored out so both
  /// the contract and endorsement letter templates can share it.
  Uint8List _fillTemplateGeneric(
    Uint8List templateBytes,
    Map<String, String> replacements,
  ) {
    final archive = ZipDecoder().decodeBytes(templateBytes);
    final outArchive = Archive();

    for (final file in archive) {
      if (!file.isFile) continue;

      if (file.name == 'word/document.xml') {
        var xml = utf8.decode(file.content as List<int>);
        xml = _normalizeRuns(xml);
        replacements.forEach((token, value) {
          xml = xml.replaceAll(token, _escapeXml(value));
        });
        final bytes = utf8.encode(xml);
        outArchive.addFile(ArchiveFile(file.name, bytes.length, bytes));
      } else {
        outArchive.addFile(
          ArchiveFile(file.name, file.content.length, file.content as List<int>),
        );
      }
    }

    final encoded = ZipEncoder().encode(outArchive);
    return Uint8List.fromList(encoded);
  }

  String _escapeXml(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}