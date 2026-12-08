import 'package:flutter/material.dart';
import '../models.dart';
import '../services/report_service.dart';
import '../theme.dart';
import '../widgets.dart';

/// Complaint form, used by buyers (to report a seller) and sellers (to report a buyer).
Future<void> showReportSheet(
  BuildContext context, {
  required String reportedId,
  required String reportedName,
  required String reportedRole, // 'seller' | 'buyer'
  String? productId,
  String? productTitle,
  String? chatId,
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: kBg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _ReportForm(
        reportedId: reportedId, reportedName: reportedName, reportedRole: reportedRole,
        productId: productId, productTitle: productTitle, chatId: chatId),
  );
  if (sent == true && context.mounted) snack(context, 'Report sent. An admin will review it.');
}

class _ReportForm extends StatefulWidget {
  final String reportedId, reportedName, reportedRole;
  final String? productId, productTitle, chatId;
  const _ReportForm({
    required this.reportedId, required this.reportedName, required this.reportedRole,
    this.productId, this.productTitle, this.chatId,
  });
  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  String _reason = reportReasons.first;
  final _details = TextEditingController();
  bool _busy = false;
  String? _err;

  Future<void> _send() async {
    if (_details.text.trim().length < 10) {
      return setState(() => _err = 'Please describe what happened (at least a sentence).');
    }
    setState(() { _busy = true; _err = null; });
    try {
      await ReportService.submit(
        reportedId: widget.reportedId, reportedName: widget.reportedName,
        reportedRole: widget.reportedRole, reason: _reason, details: _details.text.trim(),
        productId: widget.productId, productTitle: widget.productTitle, chatId: widget.chatId,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { _err = 'Couldn’t send your report. Check your connection and try again.'; _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Report ${widget.reportedName}',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text('Reporting the ${widget.reportedRole}'
                '${widget.productTitle == null ? '' : ' · ${widget.productTitle}'}',
                style: const TextStyle(color: kMuted)),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _reason, isExpanded: true,
              decoration: const InputDecoration(labelText: 'Reason'),
              items: reportReasons.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
              onChanged: (v) => setState(() => _reason = v!),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _details, maxLines: 4, maxLength: 600,
              decoration: const InputDecoration(labelText: 'What happened?'),
            ),
            ErrorText(_err),
            const SizedBox(height: 12),
            FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending…' : 'Send report')),
          ]),
        ),
      );
}
