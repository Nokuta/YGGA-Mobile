/*
Commentary for this file

Shared widgets and helpers:
- toast(), errorText() and guard(): show success or error messages (the replacement for flash_set / flash_render).
- StatusChip: the coloured status_badge().
- YggaLogo, AccountPhoto (placeholder when no photo), InfoBanner, SectionCard, KeyValue.
- AsyncView: loads data, shows a spinner or error, and supports pull to refresh.
- confirmDialog and showFormDialog: confirmation and small form dialogs. showFormDialog keeps the dialog open and shows
  the error inside it when onSubmit returns a message, so typed input is not lost.
*/

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/types.dart';
import '../data/repository.dart';

const Color kDark = Color(0xFF212529);
const Color kYellow = Color(0xFFFFC107);

final ButtonStyle yellowButton = FilledButton.styleFrom(backgroundColor: kYellow, foregroundColor: Colors.black);

void toast(BuildContext context, String message, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
  ));
}

String errorText(Object e) => e is AppException ? e.message : 'Terjadi kesalahan: $e';

Future<bool> guard(BuildContext context, Future<String?> Function() action) async {
  try {
    final msg = await action();
    if (msg != null && context.mounted) toast(context, msg);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, errorText(e), error: true);
    return false;
  }
}

Color statusColor(String s) {
  switch (s) {
    case 'tersedia':
    case 'lunas':
    case 'aktif':
      return const Color(0xFF198754);
    case 'dipesan':
    case 'pending':
    case 'menunggu_verifikasi':
    case 'menunggu':
      return const Color(0xFFB45309);
    case 'selesai':
      return const Color(0xFF0D6EFD);
    case 'batal':
    case 'ditolak':
    case 'nonaktif':
    case 'owner':
      return const Color(0xFFDC3545);
    case 'diproses':
    case 'staff':
      return const Color(0xFF0AA2C0);
    case 'ditangguhkan':
      return kDark;
    default:
      return const Color(0xFF6C757D);
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: statusColor(status), borderRadius: BorderRadius.circular(10)),
      child: Text(
        statusLabel(status),
        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class YggaLogo extends StatelessWidget {
  const YggaLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return const Text.rich(TextSpan(children: [
      TextSpan(text: 'YG', style: TextStyle(color: Colors.white)),
      TextSpan(text: 'GA', style: TextStyle(color: kYellow)),
    ]), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22));
  }
}

class AccountPhoto extends StatelessWidget {
  const AccountPhoto({super.key, required this.file, this.aspect = 16 / 9, this.sub = 'akun'});
  final Object? file;
  final double aspect;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final f = repo.uploadFile(sub, file);
    return AspectRatio(
      aspectRatio: aspect,
      child: f == null
          ? Container(
              color: const Color(0xFF1B2330),
              alignment: Alignment.center,
              child: const Column(mainAxisSize: MainAxisSize.min, children: [
                Text('YGGA', style: TextStyle(color: Colors.white54, fontSize: 22, fontWeight: FontWeight.bold)),
                Text('Foto belum tersedia', style: TextStyle(color: Colors.white38, fontSize: 11)),
              ]),
            )
          : Image.file(f, fit: BoxFit.cover, width: double.infinity),
    );
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner(this.text, {super.key, this.color = const Color(0xFFFFF3CD)});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: const TextStyle(fontSize: 13, color: Colors.black87)),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(padding: padding, child: child),
    );
  }
}

class KeyValue extends StatelessWidget {
  const KeyValue(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 110, child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 13))),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}

class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, required this.loader, required this.builder});
  final Future<T> Function() loader;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  late Future<T> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.loader();
  }

  Future<void> _reload() async {
    final f = widget.loader();
    setState(() => _future = f);
    try {
      await f;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(errorText(snap.error!))));
        }
        return RefreshIndicator(onRefresh: _reload, child: widget.builder(context, snap.data as T, _reload));
      },
    );
  }
}

Future<bool> confirmDialog(BuildContext context, String text, {String ok = 'Ya'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(text),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
      ],
    ),
  );
  return r ?? false;
}

class FieldSpec {
  const FieldSpec(this.key, this.label,
      {this.initial = '', this.obscure = false, this.keyboard, this.lines = 1, this.hint});
  final String key;
  final String label;
  final String initial;
  final bool obscure;
  final TextInputType? keyboard;
  final int lines;
  final String? hint;
}

Future<bool> showFormDialog(
  BuildContext context, {
  required String title,
  required List<FieldSpec> fields,
  required Future<String?> Function(Map<String, String> values) onSubmit,
  String submitLabel = 'Simpan',
}) async {
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _FormDialog(title: title, fields: fields, onSubmit: onSubmit, submitLabel: submitLabel),
  );
  return r ?? false;
}

class _FormDialog extends StatefulWidget {
  const _FormDialog({required this.title, required this.fields, required this.onSubmit, required this.submitLabel});
  final String title;
  final List<FieldSpec> fields;
  final Future<String?> Function(Map<String, String>) onSubmit;
  final String submitLabel;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  late final Map<String, TextEditingController> _c = {
    for (final f in widget.fields) f.key: TextEditingController(text: f.initial),
  };
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? err;
    try {
      err = await widget.onSubmit({for (final e in _c.entries) e.key: e.value.text});
    } catch (e) {
      err = errorText(e);
    }
    if (!mounted) return;
    if (err == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_error != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              color: const Color(0xFFF8D7DA),
              child: Text(_error!, style: const TextStyle(fontSize: 12)),
            ),
          for (final f in widget.fields)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                controller: _c[f.key],
                obscureText: f.obscure,
                keyboardType: f.keyboard,
                maxLines: f.obscure ? 1 : f.lines,
                decoration: InputDecoration(labelText: f.label, hintText: f.hint, border: const OutlineInputBorder(), isDense: true),
              ),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Batal')),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(widget.submitLabel)),
      ],
    );
  }
}
