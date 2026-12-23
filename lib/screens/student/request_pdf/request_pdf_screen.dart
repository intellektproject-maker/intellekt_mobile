import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/constants/colors.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';
import '../../../services/student/date_change_request_service.dart';

class RequestPdfScreen extends StatefulWidget {
  final String rollNo;
  const RequestPdfScreen({super.key, required this.rollNo});

  @override
  State<RequestPdfScreen> createState() => _RequestPdfScreenState();
}

class _RequestPdfScreenState extends State<RequestPdfScreen> {
  late Future<Map<String, dynamic>> _countFuture;

  @override
  void initState() {
    super.initState();
    _countFuture = DateChangeRequestService.getStudentCount(widget.rollNo);
  }

  void _reload() => setState(() {
    _countFuture = DateChangeRequestService.getStudentCount(widget.rollNo);
  });

  @override
  Widget build(BuildContext context) {
    const primary = Color(0xFF000153);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(backgroundColor: primary, foregroundColor: Colors.white, title: const Text('INTELLEKT')),
      body: PageReveal(child: FutureBuilder<Map<String, dynamic>>(
        future: _countFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: AppLoader());
          }
          if (snapshot.hasError) {
            return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(readableError(snapshot.error!), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                ElevatedButton(onPressed: _reload, child: const Text('Retry')),
              ]),
            ));
          }
          final data = snapshot.data ?? {};
          final count = (data['request_count'] as num?)?.toInt() ?? 0;
          return ListView(padding: const EdgeInsets.all(24), children: [
            const Text('Date Change Requests', style: TextStyle(color: primary, fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 20),
            RevealCard(color: Colors.white, child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(data['name']?.toString() ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 5),
                Text('Roll Number: ${data['roll_no'] ?? widget.rollNo}'),
                const SizedBox(height: 24),
                const Text('Total requests recorded', style: TextStyle(color: Colors.black54)),
                const SizedBox(height: 8),
                Text('$count', style: const TextStyle(color: primary, fontSize: 48, fontWeight: FontWeight.w800)),
              ]),
            )),
            const SizedBox(height: 18),
            const RevealCard(color: Colors.white, child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('For date change requests, please contact the academy.'),
                SizedBox(height: 14),
                Text('Academy Phone Number', style: TextStyle(color: Colors.black54)),
                SizedBox(height: 5),
                SelectableText('+91 96770 20049', style: TextStyle(color: primary, fontSize: 22, fontWeight: FontWeight.w800)),
              ]),
            )),
          ]);
        },
      )),
    );
  }
}
