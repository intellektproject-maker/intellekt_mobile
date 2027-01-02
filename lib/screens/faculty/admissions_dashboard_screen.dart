import 'package:intellekt_mobile/core/ui/error_notice.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/constants/colors.dart';
import '../../core/ui/motion.dart';
import '../../core/utils/readable_error.dart';
import '../../models/admission_status.dart';
import '../../providers/auth_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/admissions_service.dart';

typedef _Row = Map<String, dynamic>;

enum AdmissionsTab {
  overview('Overview'),
  students('Students'),
  payments('Payments'),
  receipts('Receipts'),
  settings('Settings');

  final String label;
  const AdmissionsTab(this.label);
}

/// Main admins only: the Admissions dashboard inside the app, view only.
/// The Genie Campus login is enough; there is no second login.
class AdmissionsDashboardScreen extends StatelessWidget {
  final AdmissionsTab initialTab;
  final AdmissionsService? service;

  const AdmissionsDashboardScreen({
    super.key,
    this.initialTab = AdmissionsTab.overview,
    this.service,
  });

  @override
  Widget build(BuildContext context) {
    final service = this.service ?? AdmissionsService.instance;
    return DefaultTabController(
      length: AdmissionsTab.values.length,
      initialIndex: initialTab.index,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: GradientAppBar(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.primary,
          title: const Text('Admissions Dashboard'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final tab in AdmissionsTab.values) Tab(text: tab.label)],
          ),
        ),
        body: SafeArea(
          child: TabBarView(children: [
            _Remote(
              service: service,
              paths: const ['overview'],
              builder: (context, data) => _overview(context, service, data[0]),
            ),
            _Remote(
              service: service,
              paths: const ['students'],
              paged: true,
              emptyTitle: 'No new students yet',
              emptyMessage: 'A student appears here 1 to 2 minutes after the '
                  'first fee payment is saved.',
              builder: (context, data) => [
                for (final row in _rows(data[0]['items']))
                  _StudentCard(row: row, service: service),
              ],
            ),
            _Remote(
              service: service,
              paths: const ['payments'],
              paged: true,
              emptyTitle: 'No payments yet',
              builder: (context, data) => [
                ..._alerts(context, service, data[0]['alerts']),
                for (final row in _rows(data[0]['items']))
                  _paymentCard(context, service, row, showStudent: true),
              ],
            ),
            _Remote(
              service: service,
              paths: const ['receipts'],
              emptyTitle: 'No receipts yet',
              builder: (context, data) => _receipts(context, service, data[0]),
            ),
            _Remote(
              service: service,
              paths: const ['groups', 'systems'],
              builder: (context, data) => _settings(data[0], data[1]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ============================================================
// SMALL HELPERS
// ============================================================

List<_Row> _rows(Object? value) => value is List
    ? value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : const [];

_Row _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

String _text(Object? value) => (value ?? '').toString().trim();

double _number(Object? value) => double.tryParse(_text(value)) ?? 0;

String _money(Object? value) =>
    NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0)
        .format(_number(value));

String _date(Object? value, {bool time = false}) {
  final date = DateTime.tryParse(_text(value));
  if (date == null) return 'Not set';
  return DateFormat(time ? 'd MMM yyyy, h:mm a' : 'd MMM yyyy')
      .format(date.toLocal());
}

/// Turns "payment_acknowledgement" into "Payment acknowledgement".
String _words(Object? value) {
  final text = _text(value).replaceAll('_', ' ');
  return text.isEmpty ? '' : text[0].toUpperCase() + text.substring(1);
}

String _classLine(_Row row) => [
      _text(row['ia_number']),
      if (_text(row['class_grade']).isNotEmpty)
        'Class ${_text(row['class_grade'])}',
      _text(row['board']),
      _text(row['academic_year']),
    ].where((part) => part.isNotEmpty).join(' • ');

const _amber = Color(0xFFB26A00);
const _muted = TextStyle(color: AppColors.textSecondary);

void _openStudent(
    BuildContext context, AdmissionsService service, String rollNo) {
  if (rollNo.isEmpty) return;
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => _StudentDetailsPage(service: service, rollNo: rollNo),
  ));
}

void _openPdf(BuildContext context, AdmissionsService service, _Row row) {
  final name = _text(row['documind_receipt_no']);
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => AdmissionPdfPage(
      service: service,
      documentId: _text(row['documind_document_id']),
      title: name.isEmpty ? 'Receipt' : name,
    ),
  ));
}

// ============================================================
// SHARED WIDGETS
// ============================================================

class _Card extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;

  const _Card({required this.child, this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: color ?? AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  final String text;
  final String? trailing;
  final Color trailingColor;

  const _Title(this.text,
      {this.trailing, this.trailingColor = AppColors.primary});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Text(
            trailing!,
            style:
                TextStyle(color: trailingColor, fontWeight: FontWeight.w700),
          ),
        ],
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
        child: Text(
          text,
          style: const TextStyle(
            color: AppColors.primary,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
}

/// A name on the left and its value on the right.
class _Line extends StatelessWidget {
  final String name;
  final String value;
  final IconData? icon;
  final Color? color;

  const _Line(this.name, this.value, {this.icon, this.color});

  factory _Line.step(AdmissionStep step) {
    final (icon, color) = switch (step.level) {
      AdmissionStepLevel.done => (
          Icons.check_circle_rounded,
          AppColors.success
        ),
      AdmissionStepLevel.waiting => (Icons.schedule_rounded, AppColors.info),
      AdmissionStepLevel.attention => (Icons.warning_amber_rounded, _amber),
      AdmissionStepLevel.failed => (Icons.cancel_rounded, AppColors.error),
    };
    return _Line(step.name, step.label, icon: icon, color: color);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 10),
          ],
          Expanded(child: Text(name)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value.isEmpty ? 'Not set' : value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: color ?? AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LogInAgain extends StatelessWidget {
  const _LogInAgain();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: AnimatedEmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'Please log in to Genie Campus again',
          message: 'You only need to do this once. After that, this page opens '
              'without asking.',
          action: FilledButton.icon(
            onPressed: () async {
              final router = GoRouter.of(context);
              await context.read<AuthProvider>().logout();
              router.go(AppRoutes.login);
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Log out now'),
          ),
        ),
      ),
    );
  }
}

/// Loads one or more pages from the server and shows them as a list, with
/// pull to refresh. [paged] adds a search box and "Load more"; the first path
/// must then answer with `items` and `total`.
class _Remote extends StatefulWidget {
  final AdmissionsService service;
  final List<String> paths;
  final List<Widget> Function(BuildContext context, List<_Row> data) builder;
  final bool paged;
  final String emptyTitle;
  final String? emptyMessage;

  const _Remote({
    required this.service,
    required this.paths,
    required this.builder,
    this.paged = false,
    this.emptyTitle = 'Nothing to show yet',
    this.emptyMessage,
  });

  @override
  State<_Remote> createState() => _RemoteState();
}

class _RemoteState extends State<_Remote> with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  List<_Row>? _data;
  int _page = 1;
  int _request = 0;
  bool _busy = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (widget.service.isReady) _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final request = ++_request;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final page = more ? _page + 1 : 1;
      final data = await Future.wait([
        for (final path in widget.paths)
          widget.service.read(path, query: _search.text, page: page),
      ]);
      // A newer search or refresh has started; drop this older answer.
      if (!mounted || request != _request) return;
      if (more) {
        data[0]['items'] = [
          ..._rows(_data?[0]['items']),
          ..._rows(data[0]['items']),
        ];
      }
      setState(() {
        _page = page;
        _data = data;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        if (e is AdmissionsLogInAgain) _data = null;
        _error = readableError(e);
      });
    } finally {
      if (mounted && request == _request) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!widget.service.isReady) return const _LogInAgain();
    final data = _data;
    if (data == null) {
      if (_error == null) return const SkeletonList(count: 5);
      return Center(
        child: SingleChildScrollView(
          child: AnimatedEmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Unable to load this page',
            message: _error,
            action: FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ),
        ),
      );
    }

    final searching = _search.text.trim().isNotEmpty;
    final children = widget.builder(context, data);
    final loaded = _rows(data[0]['items']).length;
    return Column(
      children: [
        if (widget.paged)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                hintText: 'Search name or roll number',
                prefixIcon: const Icon(Icons.search_rounded),
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: IconButton(
                  tooltip: 'Clear search',
                  onPressed: () {
                    _search.clear();
                    _load();
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ErrorNotice(_error!, onRetry: _load),
          ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                if (children.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 60),
                    child: AnimatedEmptyState(
                      title: searching ? 'Nothing found' : widget.emptyTitle,
                      message: searching
                          ? 'Check the name or roll number.'
                          : widget.emptyMessage,
                    ),
                  ),
                ...children,
                if (widget.paged && loaded < _number(data[0]['total']))
                  OutlinedButton(
                    onPressed: _busy ? null : () => _load(more: true),
                    child: Text(_busy ? 'Loading...' : 'Load more'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// OVERVIEW
// ============================================================

List<Widget> _overview(
    BuildContext context, AdmissionsService service, _Row data) {
  final m = _map(data['metrics']);
  String count(String key) => _number(m[key]).toStringAsFixed(0);
  final agreed = _number(m['total_agreed_fees']);
  final share =
      agreed <= 0 ? 0 : (_number(m['total_collected']) / agreed * 100).round();

  Widget group(String title, String key, String name) {
    final rows = _rows(data[key]);
    if (rows.isEmpty) return const SizedBox.shrink();
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Title(title),
          const SizedBox(height: 6),
          for (final row in rows)
            _Line(
              '${_text(row[name])} (${_number(row['students']).toStringAsFixed(0)})',
              '${_money(row['collected'])} of ${_money(row['agreed'])}',
            ),
        ],
      ),
    );
  }

  final dues = _rows(data['upcoming_dues']);
  final months = _rows(data['monthly']);
  return [
    _Card(
      color: AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Total collected', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 4),
          Text(
            _money(m['total_collected']),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            '$share% of ${_money(agreed)}',
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    ),
    _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Title('Students and fees'),
          const SizedBox(height: 6),
          _Line('Students', count('total_students')),
          _Line('Fully paid', count('paid_students')),
          _Line('Partly paid', count('partially_paid_students')),
          _Line('Not paid', count('unpaid_students')),
          _Line('Balance to collect', _money(m['total_outstanding'])),
          _Line('Due in 30 days', count('upcoming_payments')),
          _Line('Overdue', count('overdue_payments'),
              color: _number(m['overdue_payments']) > 0
                  ? AppColors.error
                  : null),
        ],
      ),
    ),
    _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Title('Needs attention'),
          const SizedBox(height: 6),
          for (final (name, key) in const [
            ('Receipts waiting', 'pending_receipts'),
            ('Payments to verify', 'pending_verifications'),
            ('Fee changes to check', 'decreased_fee_alerts'),
            ('Failed steps', 'failed_workflows'),
          ])
            _Line(name, count(key),
                color: _number(m[key]) > 0 ? _amber : AppColors.success),
          const SizedBox(height: 4),
          Text('Last checked: ${_date(data['last_checked_at'], time: true)}',
              style: _muted),
        ],
      ),
    ),
    ..._alerts(context, service, data['alerts']),
    if (dues.isNotEmpty) ...[
      const _Heading('Fees due'),
      for (final row in dues)
        _Card(
          onTap: () => _openStudent(context, service, _text(row['ia_number'])),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Title(
                _text(row['student_name']),
                trailing: _money(row['balance_fee']),
                trailingColor: row['due_status'] == 'Overdue'
                    ? AppColors.error
                    : AppColors.primary,
              ),
              const SizedBox(height: 4),
              Text(_classLine(row), style: _muted),
              Text(
                row['next_due_date'] == null
                    ? 'No due date'
                    : '${_text(row['due_status'])}: ${_date(row['next_due_date'])}',
                style: _muted,
              ),
            ],
          ),
        ),
    ],
    if (months.isNotEmpty)
      _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Title('Collected by admission month'),
            const SizedBox(height: 6),
            for (final row in months)
              _Line(
                '${_text(row['month'])} (${_number(row['admissions']).toStringAsFixed(0)})',
                _money(row['collected']),
              ),
          ],
        ),
      ),
    group('Collected by board', 'by_board', 'board'),
    group('Collected by class', 'by_class', 'class_grade'),
  ];
}

List<Widget> _alerts(
    BuildContext context, AdmissionsService service, Object? value) {
  final rows = _rows(value);
  if (rows.isEmpty) return const [];
  return [
    const _Heading('Payments to check'),
    for (final row in rows) _alertCard(context, service, row),
  ];
}

Widget _alertCard(
    BuildContext context, AdmissionsService service, _Row row) {
  final roll = _text(row['ia_number']);
  final name = _text(row['student_name']);
  final status = _text(row['last_verified_status']);
  return _Card(
    color: const Color(0xFFFFF8E8),
    onTap: () => _openStudent(context, service, roll),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(name.isEmpty ? roll : name),
        const SizedBox(height: 4),
        Text(
          'Paid ${_money(row['last_seen_fee_paid'])}, '
          'before ${_money(row['previous_fee_paid'])}',
        ),
        Text(
          status == 'decreased_fee_paid'
              ? 'The fee paid went down. Please check it.'
              : _words(status),
          style: const TextStyle(color: _amber, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

// ============================================================
// STUDENTS
// ============================================================

class _StudentCard extends StatelessWidget {
  final _Row row;
  final AdmissionsService service;

  const _StudentCard({required this.row, required this.service});

  @override
  Widget build(BuildContext context) {
    final item = AdmissionStatus.fromJson(row);
    return _Card(
      onTap: () => _openStudent(context, service, item.rollNo),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Title(
            item.studentName.isEmpty ? item.rollNo : item.studentName,
            trailing: item.allDone ? 'All done' : null,
            trailingColor: AppColors.success,
          ),
          const SizedBox(height: 4),
          Text(_classLine(row), style: _muted),
          const SizedBox(height: 4),
          Text('Paid ${_money(row['paid_amount'])} '
              'of ${_money(row['agreed_fee'])}'),
          const Divider(height: 22),
          for (final step in item.steps) _Line.step(step),
        ],
      ),
    );
  }
}

class _StudentDetailsPage extends StatelessWidget {
  final AdmissionsService service;
  final String rollNo;

  const _StudentDetailsPage({required this.service, required this.rollNo});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.primary,
        title: Text(rollNo),
      ),
      body: SafeArea(
        child: _Remote(
          service: service,
          paths: ['students/${Uri.encodeComponent(rollNo)}'],
          builder: (context, data) => _details(context, data[0]),
        ),
      ),
    );
  }

  List<Widget> _details(BuildContext context, _Row data) {
    final s = _map(data['student']);
    final invite = _map(data['group_invite']);
    final payments = _rows(data['payments']);
    final messages = _rows(data['messages']);
    final timeline = _rows(data['timeline']);

    Widget event(String name, AdmissionStep step, _Row row) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Line.step(AdmissionStep(name, step.label, step.level)),
            Text(
              [
                _date(row['created_at'] ?? row['sent_at'], time: true),
                if (_text(row['problem']).isNotEmpty) _text(row['problem']),
              ].join('\n'),
              style: _muted,
            ),
            const SizedBox(height: 8),
          ],
        );

    return [
      _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Title(
              _text(s['student_name']),
              trailing: s['is_archived'] == true ? 'Archived' : null,
              trailingColor: AppColors.textSecondary,
            ),
            const SizedBox(height: 8),
            _Line('Roll number', _text(s['ia_number'])),
            _Line('Class', _text(s['class_grade'])),
            _Line('Board', _text(s['board'])),
            _Line('Subjects', _text(s['subjects'])),
            _Line('Year', _text(s['academic_year'])),
            _Line('Admission date', _date(s['admission_date'])),
            _Line('Parent', _text(s['parent_name'])),
            _Line('Parent phone', _text(s['parent_phone_masked'])),
          ],
        ),
      ),
      _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Title('Fees'),
            const SizedBox(height: 8),
            _Line('Total fee', _money(s['gross_fee'])),
            _Line('Discount', _money(s['discount_amount'])),
            _Line('Agreed fee', _money(s['agreed_fee'])),
            _Line('Paid', _money(s['paid_amount'])),
            _Line('Balance', _money(s['balance_fee'])),
            _Line('Next due', _date(s['next_due_date'])),
          ],
        ),
      ),
      for (final row in _rows(data['alerts']))
        if (_needsCheck(row)) _alertCard(context, service, row),
      _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Title('Contact and group'),
            const SizedBox(height: 8),
            _Line('Google Contact', _text(data['contact_status'])),
            _Line('Saved as', _text(data['contact_name'])),
            _Line('WhatsApp group', _text(data['batch_group'])),
            if (invite.isNotEmpty)
              event(
                'Group invite',
                AdmissionStatus.messageStep('', _text(invite['status'])),
                invite,
              ),
          ],
        ),
      ),
      if (payments.isNotEmpty) ...[
        const _Heading('Payments'),
        for (final row in payments) _paymentCard(context, service, row),
      ],
      if (messages.isNotEmpty)
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Title('WhatsApp messages'),
              const SizedBox(height: 8),
              for (final row in messages)
                event(
                  _words(row['template_name']),
                  AdmissionStatus.messageStep('', _text(row['status'])),
                  row,
                ),
            ],
          ),
        ),
      if (timeline.isNotEmpty)
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Title('History'),
              const SizedBox(height: 8),
              for (final row in timeline)
                event(
                  _words(row['workflow_name']),
                  switch (_text(row['status'])) {
                    'success' => const AdmissionStep(
                        '', 'Done', AdmissionStepLevel.done),
                    'error' => const AdmissionStep(
                        '', 'Failed', AdmissionStepLevel.failed),
                    'retrying' => const AdmissionStep(
                        '', 'Trying again', AdmissionStepLevel.waiting),
                    final other => AdmissionStep(
                        '', _words(other), AdmissionStepLevel.attention),
                  },
                  row,
                ),
            ],
          ),
        ),
    ];
  }

  static bool _needsCheck(_Row row) {
    final status = _text(row['last_verified_status']).toLowerCase();
    return const ['pending verification', 'decreased', 'manual', 'exceeds']
        .any(status.contains);
  }
}

// ============================================================
// PAYMENTS, RECEIPTS, SETTINGS
// ============================================================

Widget _pdfButton(BuildContext context, AdmissionsService service, _Row row) {
  if (_text(row['documind_document_id']).isEmpty) {
    return const Text('PDF not ready', style: _muted);
  }
  return OutlinedButton.icon(
    onPressed: () => _openPdf(context, service, row),
    icon: const Icon(Icons.picture_as_pdf_outlined),
    label: const Text('Open PDF'),
  );
}

Widget _paymentCard(BuildContext context, AdmissionsService service, _Row row,
    {bool showStudent = false}) {
  final verified = row['verified'] == true;
  return _Card(
    onTap: showStudent
        ? () => _openStudent(context, service, _text(row['ia_number']))
        : null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          showStudent
              ? _text(row['student_name'])
              : 'Payment ${_text(row['installment_no'])}',
          trailing: _money(row['amount']),
        ),
        const SizedBox(height: 4),
        if (showStudent) Text(_text(row['ia_number']), style: _muted),
        Text(_date(row['payment_date'], time: true), style: _muted),
        Text(
          [_text(row['payment_method']), _text(row['transaction_ref'])]
              .where((part) => part.isNotEmpty)
              .join(' • '),
          style: _muted,
        ),
        const SizedBox(height: 4),
        Text(
          verified ? 'Verified' : 'Not verified yet',
          style: TextStyle(
            color: verified ? AppColors.success : _amber,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        _pdfButton(context, service, row),
      ],
    ),
  );
}

List<Widget> _receipts(
    BuildContext context, AdmissionsService service, _Row data) {
  final queue = _rows(data['queue']);
  return [
    if (queue.isNotEmpty) ...[
      const _Heading('Waiting or failed'),
      for (final row in queue)
        _Card(
          color: const Color(0xFFFFF8E8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Title(_text(row['ia_number']),
                  trailing: _text(row['status']), trailingColor: _amber),
              const SizedBox(height: 4),
              Text('Tried ${_number(row['retry_count']).toStringAsFixed(0)} '
                  'times'),
              if (row['next_retry_at'] != null)
                Text('Next try: ${_date(row['next_retry_at'], time: true)}'),
              if (_text(row['problem']).isNotEmpty)
                Text(_text(row['problem']), style: _muted),
            ],
          ),
        ),
      const _Heading('Receipts'),
    ],
    for (final row in _rows(data['items']))
      _Card(
        onTap: () => _openStudent(context, service, _text(row['ia_number'])),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Title(
              _text(row['student_name']),
              trailing: _money(row['latest_payment_amount']),
            ),
            const SizedBox(height: 4),
            Text(_classLine(row), style: _muted),
            Text(
              [
                _text(row['document_type_label']),
                _text(row['documind_receipt_no']),
              ].where((part) => part.isNotEmpty).join(' • '),
              style: _muted,
            ),
            _Line('Document', _text(row['doc_status'])),
            _Line('Payment', _words(row['verification_status'])),
            _Line('Date', _date(row['generation_date'])),
            const SizedBox(height: 6),
            _pdfButton(context, service, row),
          ],
        ),
      ),
  ];
}

List<Widget> _settings(_Row groups, _Row systems) {
  return [
    const _Heading('WhatsApp groups'),
    for (final row in _rows(groups['items']))
      _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Title(
              _text(row['group_name']),
              trailing: row['is_active'] == true ? 'Active' : 'Off',
              trailingColor: row['is_active'] == true
                  ? AppColors.success
                  : AppColors.textSecondary,
            ),
            const SizedBox(height: 4),
            Text(
              [
                _text(row['board']),
                'Class ${_text(row['class_grade'])}',
                _text(row['subject']),
                _text(row['batch']),
              ].where((part) => part.isNotEmpty).join(' • '),
              style: _muted,
            ),
            _Line(
              'Invite link',
              row['has_link'] == true ? 'Added' : 'Missing',
              color: row['has_link'] == true ? AppColors.success : _amber,
            ),
          ],
        ),
      ),
    const _Heading('Connected systems'),
    for (final row in _rows(systems['items']))
      _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Title(_text(row['name'])),
            const SizedBox(height: 4),
            Text(_text(row['status'])),
            if (row['last_poll_at'] != null)
              Text('Last checked: ${_date(row['last_poll_at'], time: true)}',
                  style: _muted),
            if (_text(row['problem']).isNotEmpty)
              Text(_text(row['problem']), style: _muted),
          ],
        ),
      ),
  ];
}

/// Shows one acknowledgement or receipt, with the phone's share and print.
class AdmissionPdfPage extends StatelessWidget {
  final AdmissionsService service;
  final String documentId;
  final String title;

  const AdmissionPdfPage({
    super.key,
    required this.service,
    required this.documentId,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GradientAppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.primary,
        title: Text(title),
      ),
      body: PdfPreview(
        build: (_) => service.readPdf(documentId),
        pdfFileName: '$title.pdf',
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        onError: (context, error) => Center(
          child: AnimatedEmptyState(
            icon: Icons.picture_as_pdf_outlined,
            title: 'Could not open the PDF',
            message: readableError(error),
          ),
        ),
      ),
    );
  }
}
