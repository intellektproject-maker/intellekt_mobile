import 'package:flutter/material.dart';

import '../../core/constants/colors.dart';
import '../../core/ui/motion.dart';
import '../../core/utils/readable_error.dart';
import '../../models/admission_status.dart';
import '../../services/admissions_service.dart';

/// Admin only: what happened after each new student's payment (PDF, Google
/// Contact, WhatsApp, group invite). Read only. Data comes from Admissions.
class AdmissionStatusScreen extends StatefulWidget {
  final AdmissionsService? service;

  const AdmissionStatusScreen({super.key, this.service});

  @override
  State<AdmissionStatusScreen> createState() => _AdmissionStatusScreenState();
}

class _AdmissionStatusScreenState extends State<AdmissionStatusScreen> {
  late final AdmissionsService _service =
      widget.service ?? AdmissionsService.instance;

  final _username = TextEditingController();
  final _password = TextEditingController();
  final _search = TextEditingController();

  List<AdmissionStatus> _items = [];
  int _total = 0;
  int _page = 1;
  int _request = 0;
  bool _busy = false;
  bool _loaded = false;
  bool _hidePassword = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_service.isSignedIn) _load();
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy) return;
    if (_username.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your Admissions username and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.signIn(_username.text, _password.text);
      _password.clear();
      if (!mounted) return;
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = readableError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load({bool more = false}) async {
    final request = ++_request;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final page = more ? _page + 1 : 1;
      final result =
          await _service.fetchStatuses(query: _search.text, page: page);
      // A newer search or refresh has started; drop this older answer.
      if (!mounted || request != _request) return;
      setState(() {
        _page = page;
        _items = more ? [..._items, ...result.items] : result.items;
        _total = result.total;
        _loaded = true;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        if (e is AdmissionsSignInRequired) {
          _items = [];
          _loaded = false;
        }
        _error = readableError(e);
      });
    } finally {
      if (mounted && request == _request) setState(() => _busy = false);
    }
  }

  void _signOut() {
    _request++;
    _service.signOut();
    setState(() {
      _items = [];
      _loaded = false;
      _busy = false;
      _error = null;
      _search.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = _service.isSignedIn;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Admission Status'),
        actions: [
          if (signedIn) ...[
            IconButton(
              tooltip: 'Refresh',
              onPressed: _busy ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              tooltip: 'Sign out of Admissions',
              onPressed: _signOut,
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ],
      ),
      body: SafeArea(child: signedIn ? _buildList() : _buildSignIn()),
    );
  }

  Widget _buildSignIn() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Sign in to Admissions',
          style: TextStyle(
            color: AppColors.primary,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Use your Admissions dashboard login, not your Genie Campus login. '
          'You will need to sign in again after some time.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _username,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Admissions username',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _password,
          obscureText: _hidePassword,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _signIn(),
          decoration: InputDecoration(
            labelText: 'Admissions password',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: _hidePassword ? 'Show password' : 'Hide password',
              onPressed: () => setState(() => _hidePassword = !_hidePassword),
              icon: Icon(_hidePassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: AppColors.error)),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _signIn,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(_busy ? 'Signing in...' : 'Sign in'),
          ),
        ),
      ],
    );
  }

  Widget _buildList() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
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
        if (_error != null && _loaded)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(_error!, style: const TextStyle(color: AppColors.error)),
          ),
        Expanded(child: _buildResults()),
      ],
    );
  }

  Widget _buildResults() {
    if (!_loaded) {
      if (_error != null) {
        return Center(
          child: AnimatedEmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Unable to load status',
            message: _error,
            action: FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ),
        );
      }
      return const SkeletonList(count: 5);
    }

    final searching = _search.text.trim().isNotEmpty;
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 60),
              child: AnimatedEmptyState(
                title: searching ? 'No student found' : 'No new students yet',
                message: searching
                    ? 'Check the name or roll number.'
                    : 'A student appears here 1 to 2 minutes after the first '
                        'fee payment is saved.',
              ),
            ),
          for (final item in _items) _StudentCard(item: item),
          if (_items.length < _total)
            OutlinedButton(
              onPressed: _busy ? null : () => _load(more: true),
              child: Text(_busy ? 'Loading...' : 'Load more'),
            ),
        ],
      ),
    );
  }
}

class _StudentCard extends StatelessWidget {
  final AdmissionStatus item;

  const _StudentCard({required this.item});

  static String _money(double value) => '₹${value.toStringAsFixed(0)}';

  @override
  Widget build(BuildContext context) {
    final details = [
      item.rollNo,
      if (item.classGrade.isNotEmpty) 'Class ${item.classGrade}',
      if (item.board.isNotEmpty) item.board,
      if (item.academicYear.isNotEmpty) item.academicYear,
    ].join(' • ');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.studentName.isEmpty ? item.rollNo : item.studentName,
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (item.allDone)
                const Text(
                  'All done',
                  style: TextStyle(
                    color: AppColors.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(details, style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 4),
          Text(
            'Paid ${_money(item.paidAmount)} of ${_money(item.agreedFee)}',
            style: const TextStyle(color: AppColors.textPrimary),
          ),
          const Divider(height: 22),
          for (final step in item.steps) _StepRow(step: step),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  final AdmissionStep step;

  const _StepRow({required this.step});

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (step.level) {
      AdmissionStepLevel.done => (Icons.check_circle_rounded, AppColors.success),
      AdmissionStepLevel.waiting => (Icons.schedule_rounded, AppColors.info),
      AdmissionStepLevel.attention => (
          Icons.warning_amber_rounded,
          const Color(0xFFB26A00),
        ),
      AdmissionStepLevel.failed => (Icons.cancel_rounded, AppColors.error),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(step.name)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              step.label,
              textAlign: TextAlign.end,
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
