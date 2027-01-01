/// How one automation step of a new admission is going.
enum AdmissionStepLevel { done, waiting, attention, failed }

class AdmissionStep {
  final String name;
  final String label;
  final AdmissionStepLevel level;

  const AdmissionStep(this.name, this.label, this.level);
}

/// One new student from the Admissions app, with the result of each
/// automatic step after the first payment.
class AdmissionStatus {
  final String rollNo;
  final String studentName;
  final String classGrade;
  final String board;
  final String academicYear;
  final double agreedFee;
  final double paidAmount;
  final AdmissionStep pdf;
  final AdmissionStep contact;
  final AdmissionStep whatsApp;
  final AdmissionStep groupInvite;

  const AdmissionStatus({
    required this.rollNo,
    required this.studentName,
    required this.classGrade,
    required this.board,
    required this.academicYear,
    required this.agreedFee,
    required this.paidAmount,
    required this.pdf,
    required this.contact,
    required this.whatsApp,
    required this.groupInvite,
  });

  List<AdmissionStep> get steps => [pdf, contact, whatsApp, groupInvite];

  bool get allDone => steps.every((s) => s.level == AdmissionStepLevel.done);

  factory AdmissionStatus.fromJson(Map<String, dynamic> json) {
    String text(String key) => (json[key] ?? '').toString().trim();
    double number(String key) => double.tryParse(text(key)) ?? 0;

    return AdmissionStatus(
      rollNo: text('ia_number'),
      studentName: text('student_name'),
      classGrade: text('class_grade'),
      board: text('board'),
      academicYear: text('academic_year'),
      agreedFee: number('agreed_fee'),
      paidAmount: number('paid_amount'),
      pdf: _pdfStep(
        hasDocument: text('documind_document_id').isNotEmpty ||
            text('documind_receipt_no').isNotEmpty,
        feeStatus: text('fee_verification_status'),
      ),
      contact: _contactStep(text('contact_sync_status')),
      whatsApp: _messageStep('WhatsApp', text('whatsapp_pdf_status')),
      groupInvite:
          _messageStep('Group invite', text('whatsapp_group_invite_status')),
    );
  }

  static AdmissionStep _pdfStep({
    required bool hasDocument,
    required String feeStatus,
  }) {
    const name = 'PDF';
    final status = feeStatus.toLowerCase();
    // A later payment can be waiting while the first PDF already exists.
    if (status.contains('queued')) {
      return const AdmissionStep(
          name, 'Waiting, will retry', AdmissionStepLevel.waiting);
    }
    if (status.contains('manual verification')) {
      return const AdmissionStep(
          name, 'Check the payment', AdmissionStepLevel.attention);
    }
    if (hasDocument) {
      return const AdmissionStep(name, 'Created', AdmissionStepLevel.done);
    }
    return const AdmissionStep(name, 'Waiting', AdmissionStepLevel.waiting);
  }

  static AdmissionStep _contactStep(String raw) {
    const name = 'Google Contact';
    final status = raw.toLowerCase();
    if (status.startsWith('saved') ||
        status.startsWith('already exists') ||
        status == 'synced') {
      return const AdmissionStep(name, 'Saved', AdmissionStepLevel.done);
    }
    if (status.startsWith('failed')) {
      return const AdmissionStep(name, 'Failed', AdmissionStepLevel.failed);
    }
    if (status.isEmpty ||
        status.contains('pending') ||
        status.startsWith('held')) {
      return const AdmissionStep(name, 'Waiting', AdmissionStepLevel.waiting);
    }
    return AdmissionStep(name, raw, AdmissionStepLevel.attention);
  }

  static AdmissionStep _messageStep(String name, String raw) {
    final status = raw.toLowerCase();
    AdmissionStep step(String label, AdmissionStepLevel level) =>
        AdmissionStep(name, label, level);

    switch (status) {
      case 'read':
        return step('Read', AdmissionStepLevel.done);
      case 'delivered':
        return step('Delivered', AdmissionStepLevel.done);
      case 'sent':
      case 'api_accepted':
      case 'duplicate_prevented':
        return step('Sent', AdmissionStepLevel.done);
      case '':
      case 'pending':
      case 'queued':
        return step('Waiting', AdmissionStepLevel.waiting);
      case 'failed':
        return step('Failed', AdmissionStepLevel.failed);
      case 'failed_permanent':
        return step('Failed, not retrying', AdmissionStepLevel.failed);
      case 'pending_group_configuration':
        return step('No group link', AdmissionStepLevel.attention);
      case 'skipped_opted_out':
      case 'cancelled_permission_declined':
        return step('Parent opted out', AdmissionStepLevel.attention);
      case 'skipped_send_disabled':
        return step('WhatsApp is off', AdmissionStepLevel.attention);
      case 'needs_reconciliation':
        return step('Check needed', AdmissionStepLevel.attention);
    }
    if (status.startsWith('held')) {
      return step('Waiting', AdmissionStepLevel.waiting);
    }
    if (status.startsWith('skipped') ||
        status.startsWith('cancelled') ||
        status.startsWith('blocked')) {
      return step('Not sent', AdmissionStepLevel.attention);
    }
    return step(raw.replaceAll('_', ' '), AdmissionStepLevel.attention);
  }
}
