/*
Commentary for this file

Customer screens, mapped from customer/pembayaran.php, customer/pesanan.php and customer/komplain.php:
- PaymentPage: orders waiting for payment, method choice and proof upload from the gallery (JPG, PNG, WEBP, maximum
  2 MB, content checked). Shows the staff rejection note so the customer can upload again before the deadline.
- OrdersPage: order history with status, cancel for pending orders, confirm completion, and game credentials that are
  decrypted only for lunas or selesai orders.
- ComplaintPage: complaint form limited to paid orders inside the 3 day window, plus the status and staff response of
  earlier complaints.
*/

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../core/constants.dart';
import '../core/format.dart';
import '../core/types.dart';
import '../data/repository.dart';
import '../state/session.dart';
import 'widgets.dart';

class PaymentPage extends StatefulWidget {
  const PaymentPage({super.key});

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  int? _selected;

  @override
  void initState() {
    super.initState();
    _selected = focusOrderId.value;
    focusOrderId.value = null;
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Row>>(
      loader: repo.pendingOrders,
      builder: (context, list, reload) {
        Row? sel;
        for (final o in list) {
          if (asInt(o['id']) == _selected) sel = o;
        }
        if (list.isEmpty) {
          return ListView(physics: const AlwaysScrollableScrollPhysics(), children: const [
            Padding(padding: EdgeInsets.all(12), child: InfoBanner('Tidak ada order yang menunggu pembayaran.', color: Color(0xFFCFF4FC))),
          ]);
        }
        return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 24), children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Pembayaran', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          ),
          if (sel != null) _selectedCard(sel, reload),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Order menunggu pembayaran', style: Theme.of(context).textTheme.titleSmall),
          ),
          for (final o in list)
            SectionCard(
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(asStr(o['kode_order']), style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text('${o['kode_akun']} \u00b7 ${o['judul_listing']}', style: const TextStyle(fontSize: 12)),
                    Text('${rupiah(asDouble(o['harga_saat_beli']))} \u00b7 batas ${fmtDate(o['batas_bayar'])}',
                        style: const TextStyle(fontSize: 12, color: Colors.black54)),
                    const SizedBox(height: 4),
                    StatusChip(asInt(o['menunggu']) > 0 ? 'menunggu_verifikasi' : 'pending'),
                  ]),
                ),
                OutlinedButton(onPressed: () => setState(() => _selected = asInt(o['id'])), child: const Text('Bayar')),
              ]),
            ),
        ]);
      },
    );
  }

  Widget _selectedCard(Row o, Future<void> Function() reload) {
    final waiting = asInt(o['menunggu']) > 0;
    final note = asStr(o['catatan_tolak']);
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${o['kode_order']} \u00b7 ${o['judul_listing']}', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text('Total bayar: ${rupiah(asDouble(o['harga_saat_beli']))}', style: const TextStyle(fontWeight: FontWeight.w600)),
        Text('Batas bayar: ${fmtDate(o['batas_bayar'])}', style: const TextStyle(color: Colors.red, fontSize: 13)),
        const SizedBox(height: 6),
        const Text(transferInfo, style: TextStyle(fontSize: 12, color: Colors.black54)),
        if (note.isNotEmpty) InfoBanner('Pembayaran sebelumnya ditolak: $note', color: const Color(0xFFF8D7DA)),
        if (waiting)
          const InfoBanner('Bukti pembayaran Anda sedang menunggu verifikasi staff.')
        else
          _ProofForm(
            key: ValueKey(asInt(o['id'])),
            orderId: asInt(o['id']),
            onFinished: (ok) {
              if (ok) {
                shellTab.value = 1;
              } else {
                reload();
              }
            },
          ),
      ]),
    );
  }
}

class _ProofForm extends StatefulWidget {
  const _ProofForm({super.key, required this.orderId, required this.onFinished});
  final int orderId;
  final void Function(bool success) onFinished;

  @override
  State<_ProofForm> createState() => _ProofFormState();
}

class _ProofFormState extends State<_ProofForm> {
  String _metode = 'transfer_bank';
  XFile? _proof;
  bool _busy = false;

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (x != null && mounted) setState(() => _proof = x);
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    final ok = await guard(context, () async {
      await repo.uploadProof(orderId: widget.orderId, metode: _metode, file: _proof);
      return 'Bukti pembayaran berhasil diunggah dan menunggu verifikasi staff.';
    });
    if (!mounted) return;
    setState(() => _busy = false);
    widget.onFinished(ok);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        value: _metode,
        decoration: const InputDecoration(labelText: 'Metode pembayaran', border: OutlineInputBorder(), isDense: true),
        items: [for (final m in paymentMethods) DropdownMenuItem(value: m, child: Text(statusLabel(m)))],
        onChanged: (v) => setState(() => _metode = v ?? _metode),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: _pick,
        icon: const Icon(Icons.image_outlined),
        label: Text(_proof == null ? 'Pilih bukti transfer (JPG, PNG, WEBP, maks. 2 MB)' : _proof!.name,
            overflow: TextOverflow.ellipsis),
      ),
      const SizedBox(height: 10),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF198754)),
        onPressed: _busy ? null : _submit,
        child: const Text('Unggah bukti'),
      ),
    ]);
  }
}

class OrdersPage extends StatelessWidget {
  const OrdersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Row>>(
      loader: repo.myOrders,
      builder: (context, orders, reload) {
        return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 24), children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Pesanan Saya', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          ),
          if (orders.isEmpty) const InfoBanner('Anda belum memiliki pesanan.', color: Color(0xFFCFF4FC)),
          for (final o in orders) _OrderCard(order: o, reload: reload),
        ]);
      },
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order, required this.reload});
  final Row order;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final status = asStr(order['status_order']);
    final payStatus = asStr(order['status_bayar']);
    final id = asInt(order['id']);
    final cred = order['kredensial'] as Map<String, String>?;
    final note = asStr(order['catatan']);
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(asStr(order['kode_order']), style: const TextStyle(fontWeight: FontWeight.bold))),
          StatusChip(status),
        ]),
        Text('${order['nama_game']} \u00b7 ${order['kode_akun']} \u00b7 ${order['judul_listing']}', style: const TextStyle(fontSize: 12)),
        Text('${rupiah(asDouble(order['harga_saat_beli']))} \u00b7 ${fmtDate(order['tanggal_order'])}',
            style: const TextStyle(fontSize: 12, color: Colors.black54)),
        if (status == 'pending') ...[
          Text('Batas bayar: ${fmtDate(order['batas_bayar'])}', style: const TextStyle(color: Colors.red, fontSize: 12)),
          if (payStatus == 'menunggu_verifikasi')
            const InfoBanner('Bukti Anda sedang diperiksa staff.')
          else ...[
            if (payStatus == 'ditolak' && note.isNotEmpty) InfoBanner('Ditolak: $note', color: const Color(0xFFF8D7DA)),
            Row(children: [
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF198754)),
                onPressed: () {
                  focusOrderId.value = id;
                  shellTab.value = 2;
                },
                child: const Text('Bayar / unggah bukti'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () async {
                  if (!await confirmDialog(context, 'Batalkan order ini dan kembalikan akun ke katalog?', ok: 'Batalkan')) return;
                  if (!context.mounted) return;
                  final ok = await guard(context, () async {
                    await repo.cancelOrder(id);
                    return 'Order dibatalkan dan akun dikembalikan ke katalog.';
                  });
                  if (ok) await reload();
                },
                child: const Text('Batalkan'),
              ),
            ]),
          ],
        ],
        if (cred != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFD1E7DD), borderRadius: BorderRadius.circular(8)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Kredensial akun game', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              _credRow(context, 'Username', cred['username'] ?? '-'),
              _credRow(context, 'Password', cred['password'] ?? '-'),
            ]),
          ),
        if (status == 'lunas' || status == 'selesai')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 8, children: [
              if (status == 'lunas')
                FilledButton(
                  onPressed: () async {
                    if (!await confirmDialog(context, 'Konfirmasi bahwa akun sudah sesuai dan pesanan selesai?', ok: 'Konfirmasi')) return;
                    if (!context.mounted) return;
                    final ok = await guard(context, () async {
                      await repo.confirmDone(id);
                      return 'Pesanan dikonfirmasi selesai.';
                    });
                    if (ok) await reload();
                  },
                  child: const Text('Konfirmasi selesai'),
                ),
              if (order['bisa_komplain'] == true)
                OutlinedButton(
                  onPressed: () {
                    focusComplaintOrderId.value = id;
                    shellTab.value = 3;
                  },
                  child: const Text('Ajukan komplain'),
                ),
            ]),
          ),
      ]),
    );
  }

  Widget _credRow(BuildContext context, String label, String value) {
    return Row(children: [
      SizedBox(width: 70, child: Text(label, style: const TextStyle(fontSize: 12))),
      Expanded(child: SelectableText(value, style: const TextStyle(fontFamily: 'monospace', fontSize: 13))),
      IconButton(
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.copy, size: 16),
        onPressed: () {
          Clipboard.setData(ClipboardData(text: value));
          toast(context, '$label disalin.');
        },
      ),
    ]);
  }
}

class ComplaintPage extends StatefulWidget {
  const ComplaintPage({super.key});

  @override
  State<ComplaintPage> createState() => _ComplaintPageState();
}

class _ComplaintPageState extends State<ComplaintPage> {
  int? _orderId;
  final _judul = TextEditingController();
  final _desk = TextEditingController();
  bool _busy = false;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _orderId = focusComplaintOrderId.value;
    focusComplaintOrderId.value = null;
  }

  @override
  void dispose() {
    _judul.dispose();
    _desk.dispose();
    super.dispose();
  }

  Future<({List<Row> eligible, List<Row> complaints})> _load() async =>
      (eligible: await repo.eligibleOrders(), complaints: await repo.myComplaints());

  Future<void> _submit() async {
    setState(() => _busy = true);
    final ok = await guard(context, () async {
      await repo.createComplaint(orderId: _orderId ?? 0, judul: _judul.text, deskripsi: _desk.text);
      return 'Komplain berhasil dikirim dan menunggu penanganan staff.';
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _judul.clear();
        _desk.clear();
        _orderId = null;
        _version++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<({List<Row> eligible, List<Row> complaints})>(
      key: ValueKey(_version),
      loader: _load,
      builder: (context, data, reload) {
        final ids = data.eligible.map((e) => asInt(e['id'])).toList();
        final selected = ids.contains(_orderId) ? _orderId : null;
        return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 24), children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Komplain Akun', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          ),
          SectionCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Kirim komplain', style: TextStyle(fontWeight: FontWeight.bold)),
              if (data.eligible.isEmpty)
                const InfoBanner(
                  'Belum ada order yang dapat dikomplain. Komplain hanya untuk order lunas atau selesai, '
                  'paling lambat $complaintWindowDays hari sejak pembayaran diverifikasi.',
                  color: Color(0xFFCFF4FC),
                )
              else ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  value: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Order', border: OutlineInputBorder(), isDense: true),
                  items: [
                    for (final e in data.eligible)
                      DropdownMenuItem<int>(
                        value: asInt(e['id']),
                        child: Text('${e['kode_order']} \u00b7 ${e['kode_akun']}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _orderId = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _judul,
                  maxLength: 150,
                  decoration: const InputDecoration(labelText: 'Judul', border: OutlineInputBorder(), isDense: true),
                ),
                TextField(
                  controller: _desk,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Deskripsi masalah', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                FilledButton(style: yellowButton, onPressed: _busy ? null : _submit, child: const Text('Kirim komplain')),
              ],
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Status komplain saya', style: Theme.of(context).textTheme.titleSmall),
          ),
          if (data.complaints.isEmpty) const InfoBanner('Belum ada komplain.', color: Color(0xFFE2E3E5)),
          for (final c in data.complaints)
            SectionCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(asStr(c['judul_keluhan']), style: const TextStyle(fontWeight: FontWeight.bold))),
                  StatusChip(asStr(c['status_keluhan'])),
                ]),
                Text('${c['kode_order']} \u00b7 ${c['kode_akun']} \u00b7 ${fmtDate(c['created_at'])}',
                    style: const TextStyle(fontSize: 12, color: Colors.black54)),
                const SizedBox(height: 4),
                Text(asStr(c['deskripsi']), style: const TextStyle(fontSize: 13)),
                if (asStr(c['tanggapan']).isNotEmpty)
                  InfoBanner('Tanggapan staff${c['ditangani_oleh'] != null ? ' (${c['ditangani_oleh']})' : ''}: ${c['tanggapan']}',
                      color: const Color(0xFFD1E7DD)),
              ]),
            ),
        ]);
      },
    );
  }
}
