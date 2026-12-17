/*
Commentary for this file

Staff screens, mapped from the staff/ folder of the PHP version:
- StaffDashboard: counters for waiting payments, open complaints, available and booked accounts, plus the first queue items.
- VerifyPage: queue of payment proofs (tap the image to enlarge), approve, or reject with a mandatory note, and the
  list of recent paid payments with a receipt shortcut. Approving runs one transaction that updates payment, order and
  account together.
- ManualPaymentPage: record a manual payment for a pending order. The amount must equal the order total.
- ReceiptPage: receipt for a paid payment. Printing is replaced by copying the receipt text; add the printing package
  if a PDF or paper receipt is needed.
- AccountStatusPage: suspend or reactivate accounts (only tersedia and ditangguhkan can change).
- StaffComplaintsPage: update status (diproses or selesai) with a mandatory response.
Staff cannot change prices or delete financial data because no such method exists for the staff role in Repo.
*/

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/constants.dart';
import '../core/format.dart';
import '../core/types.dart';
import '../data/repository.dart';
import '../state/session.dart';
import 'widgets.dart';

Widget _title(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(t, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
    );

class StaffDashboard extends StatelessWidget {
  const StaffDashboard({super.key});

  Widget _stat(String label, Object value) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
              Text('$value', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AsyncView<Row>(
      loader: repo.staffDashboard,
      builder: (context, d, reload) {
        final stock = d['stock'] as Map<String, int>;
        final queue = d['queue'] as List<Row>;
        return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(12), children: [
          const Text('Dashboard Staff', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Row(children: [_stat('Menunggu verifikasi', d['menunggu']!), _stat('Komplain terbuka', d['keluhan']!)]),
          Row(children: [_stat('Akun tersedia', stock['tersedia'] ?? 0), _stat('Akun dipesan', stock['dipesan'] ?? 0)]),
          Row(children: [
            const Expanded(child: Text('Antrian verifikasi terlama', style: TextStyle(fontWeight: FontWeight.w600))),
            FilledButton(onPressed: () => shellTab.value = 1, child: const Text('Buka antrian')),
          ]),
          if (queue.isEmpty) const InfoBanner('Tidak ada pembayaran yang menunggu.', color: Color(0xFFCFF4FC)),
          for (final q in queue)
            Card(
              child: ListTile(
                title: Text('${q['kode_order']} \u00b7 ${q['nama_lengkap']}'),
                subtitle: Text('${q['kode_akun']} \u00b7 ${fmtDate(q['tanggal_bayar'])}'),
                trailing: Text(rupiah(asDouble(q['nominal'])), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
        ]);
      },
    );
  }
}

class VerifyPage extends StatelessWidget {
  const VerifyPage({super.key});

  Future<({List<Row> queue, List<Row> recent})> _load() async =>
      (queue: await repo.queue(), recent: await repo.recentPaid());

  @override
  Widget build(BuildContext context) {
    return AsyncView<({List<Row> queue, List<Row> recent})>(
      loader: _load,
      builder: (context, d, reload) {
        return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 24), children: [
          _title('Verifikasi Pembayaran'),
          if (d.queue.isEmpty) const InfoBanner('Tidak ada pembayaran yang menunggu verifikasi.', color: Color(0xFFCFF4FC)),
          for (final q in d.queue) _QueueCard(item: q, reload: reload),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Pembayaran lunas terbaru', style: Theme.of(context).textTheme.titleSmall),
          ),
          for (final r in d.recent)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ListTile(
                dense: true,
                title: Text('${r['kode_order']} \u00b7 ${r['nama_lengkap']}'),
                subtitle: Text('${fmtDate(r['verified_at'])} \u00b7 ${rupiah(asDouble(r['nominal']))}'),
                trailing: OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => ReceiptPage(paymentId: asInt(r['id']))),
                  ),
                  child: const Text('Kuitansi'),
                ),
              ),
            ),
        ]);
      },
    );
  }
}

class _QueueCard extends StatelessWidget {
  const _QueueCard({required this.item, required this.reload});
  final Row item;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final id = asInt(item['id']);
    final proof = repo.uploadFile('bukti', item['bukti_transfer']);
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${item['kode_order']} \u00b7 ${item['kode_akun']}', style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(asStr(item['judul_listing']), style: const TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 6),
        if (proof == null)
          const InfoBanner('Tanpa bukti', color: Color(0xFFE2E3E5))
        else
          GestureDetector(
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => Dialog(child: InteractiveViewer(child: Image.file(proof))),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(proof, height: 160, width: double.infinity, fit: BoxFit.cover),
            ),
          ),
        const SizedBox(height: 6),
        KeyValue('Pembeli', asStr(item['nama_lengkap'])),
        KeyValue('Nominal', '${rupiah(asDouble(item['nominal']))} (${statusLabel(asStr(item['metode']))})'),
        KeyValue('Diunggah', fmtDate(item['tanggal_bayar'])),
        const SizedBox(height: 6),
        Row(children: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF198754)),
            onPressed: () async {
              final ok = await guard(context, () async {
                await repo.approvePayment(id);
                return 'Pembayaran disetujui. Order lunas dan akun berstatus terjual.';
              });
              if (ok || context.mounted) await reload();
            },
            child: const Text('Setujui'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () async {
              final ok = await showFormDialog(
                context,
                title: 'Tolak pembayaran',
                submitLabel: 'Tolak',
                fields: const [FieldSpec('catatan', 'Alasan penolakan', lines: 3)],
                onSubmit: (v) async {
                  try {
                    await repo.rejectPayment(id, v['catatan'] ?? '');
                    return null;
                  } catch (e) {
                    return errorText(e);
                  }
                },
              );
              if (ok && context.mounted) {
                toast(context, 'Pembayaran ditolak. Customer dapat mengunggah ulang bukti.');
                await reload();
              }
            },
            child: const Text('Tolak'),
          ),
        ]),
      ]),
    );
  }
}

class ManualPaymentPage extends StatefulWidget {
  const ManualPaymentPage({super.key});

  @override
  State<ManualPaymentPage> createState() => _ManualPaymentPageState();
}

class _ManualPaymentPageState extends State<ManualPaymentPage> {
  int? _orderId;
  String _metode = 'transfer_bank';
  final _nominal = TextEditingController();
  bool _busy = false;
  int _version = 0;

  @override
  void dispose() {
    _nominal.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    int? paymentId;
    final ok = await guard(context, () async {
      paymentId = await repo.manualPayment(
        orderId: _orderId ?? 0,
        metode: _metode,
        nominal: parseNominal(_nominal.text),
      );
      return 'Pembayaran manual dicatat. Order lunas dan akun terjual.';
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _orderId = null;
        _nominal.clear();
        _version++;
      }
    });
    if (ok && paymentId != null) {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReceiptPage(paymentId: paymentId!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Row>>(
      key: ValueKey(_version),
      loader: repo.manualOrders,
      builder: (context, orders, reload) {
        final ids = orders.map((o) => asInt(o['id'])).toList();
        final selected = ids.contains(_orderId) ? _orderId : null;
        return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(12), children: [
          const Text('Pembayaran Manual', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          if (orders.isEmpty)
            const InfoBanner('Tidak ada order pending yang dapat dicatat pembayarannya.', color: Color(0xFFCFF4FC))
          else ...[
            DropdownButtonFormField<int>(
              value: selected,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Order pending', border: OutlineInputBorder(), isDense: true),
              items: [
                for (final o in orders)
                  DropdownMenuItem<int>(
                    value: asInt(o['id']),
                    child: Text(
                      '${o['kode_order']} \u00b7 ${o['nama_lengkap']} \u00b7 ${o['kode_akun']} (${rupiah(asDouble(o['harga_saat_beli']))})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _orderId = v),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _metode,
              decoration: const InputDecoration(labelText: 'Metode', border: OutlineInputBorder(), isDense: true),
              items: [for (final m in paymentMethods) DropdownMenuItem(value: m, child: Text(statusLabel(m)))],
              onChanged: (v) => setState(() => _metode = v ?? _metode),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _nominal,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Nominal (Rp)', border: OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF198754)),
              onPressed: _busy ? null : _submit,
              child: const Text('Catat pembayaran dan buat kuitansi'),
            ),
          ],
        ]);
      },
    );
  }
}

class ReceiptPage extends StatelessWidget {
  const ReceiptPage({super.key, required this.paymentId});
  final int paymentId;

  String _text(Row k) => [
        'YGGA - KUITANSI PEMBAYARAN',
        'No. KWT-${paymentId.toString().padLeft(6, '0')}',
        'Kode order: ${k['kode_order']}',
        'Diterima dari: ${k['pembeli']} (${k['no_hp']})',
        'Untuk pembelian: ${k['kode_akun']} - ${k['nama_game']} - ${k['judul_listing']}',
        'Metode: ${statusLabel(asStr(k['metode']))}',
        'Tanggal bayar: ${fmtDate(k['tanggal_bayar'])}',
        'Jumlah: ${rupiah(asDouble(k['nominal']))}',
        'Status: lunas',
        'Petugas: ${k['petugas'] ?? '-'}',
      ].join('\n');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kuitansi')),
      body: AsyncView<Row?>(
        loader: () => repo.receipt(paymentId),
        builder: (context, k, reload) {
          if (k == null) return ListView(children: const [InfoBanner('Kuitansi tidak ditemukan.')]);
          return ListView(padding: const EdgeInsets.all(12), children: [
            SectionCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Center(child: Text('YGGA', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
                const Center(child: Text('Yang Gamer Gamer Aja - jual beli akun game', style: TextStyle(fontSize: 11))),
                const Divider(height: 24),
                Center(child: Text('KUITANSI PEMBAYARAN\nNo. KWT-${paymentId.toString().padLeft(6, '0')}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold))),
                const SizedBox(height: 12),
                KeyValue('Kode order', asStr(k['kode_order'])),
                KeyValue('Diterima dari', '${k['pembeli']} (${k['no_hp']})'),
                KeyValue('Untuk pembelian', '${k['kode_akun']} \u00b7 ${k['nama_game']}\n${k['judul_listing']}'),
                KeyValue('Metode', statusLabel(asStr(k['metode']))),
                KeyValue('Tanggal bayar', fmtDate(k['tanggal_bayar'])),
                KeyValue('Jumlah', rupiah(asDouble(k['nominal']))),
                KeyValue('Status', 'lunas'),
                KeyValue('Petugas', asStr(k['petugas']).isEmpty ? '-' : asStr(k['petugas'])),
              ]),
            ),
            OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _text(k)));
                toast(context, 'Teks kuitansi disalin.');
              },
              icon: const Icon(Icons.copy),
              label: const Text('Salin kuitansi'),
            ),
          ]);
        },
      ),
    );
  }
}

class AccountStatusPage extends StatelessWidget {
  const AccountStatusPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Row>>(
      loader: repo.accountsForStatus,
      builder: (context, items, reload) {
        return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 24), children: [
          _title('Status Akun Game'),
          for (final a in items)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ListTile(
                title: Text('${a['kode_akun']} \u00b7 ${a['nama_game']}'),
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(asStr(a['judul_listing']), style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 4),
                  StatusChip(asStr(a['status'])),
                ]),
                trailing: _action(context, a, reload),
              ),
            ),
        ]);
      },
    );
  }

  Widget _action(BuildContext context, Row a, Future<void> Function() reload) {
    final status = asStr(a['status']);
    if (status != 'tersedia' && status != 'ditangguhkan') {
      return const SizedBox(width: 90, child: Text('Terkunci oleh transaksi', style: TextStyle(fontSize: 10, color: Colors.black54)));
    }
    final target = status == 'tersedia' ? 'ditangguhkan' : 'tersedia';
    return OutlinedButton(
      style: OutlinedButton.styleFrom(foregroundColor: status == 'tersedia' ? Colors.red : Colors.green),
      onPressed: () async {
        final ok = await guard(context, () => repo.toggleAccountStatus(asInt(a['id']), target));
        if (ok || context.mounted) await reload();
      },
      child: Text(status == 'tersedia' ? 'Tangguhkan' : 'Aktifkan kembali'),
    );
  }
}

class StaffComplaintsPage extends StatelessWidget {
  const StaffComplaintsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Row>>(
      loader: repo.allComplaints,
      builder: (context, items, reload) {
        return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 24), children: [
          _title('Penanganan Komplain'),
          if (items.isEmpty) const InfoBanner('Belum ada komplain.', color: Color(0xFFCFF4FC)),
          for (final c in items) _ComplaintCard(key: ValueKey(asInt(c['id'])), item: c, reload: reload),
        ]);
      },
    );
  }
}

class _ComplaintCard extends StatefulWidget {
  const _ComplaintCard({super.key, required this.item, required this.reload});
  final Row item;
  final Future<void> Function() reload;

  @override
  State<_ComplaintCard> createState() => _ComplaintCardState();
}

class _ComplaintCardState extends State<_ComplaintCard> {
  String _status = 'diproses';
  final _resp = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _resp.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await guard(context, () async {
      await repo.updateComplaint(id: asInt(widget.item['id']), status: _status, tanggapan: _resp.text);
      return 'Komplain diperbarui.';
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) await widget.reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.item;
    final done = c['status_keluhan'] == 'selesai';
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(asStr(c['judul_keluhan']), style: const TextStyle(fontWeight: FontWeight.bold))),
          StatusChip(asStr(c['status_keluhan'])),
        ]),
        Text('${c['pelapor']} (${c['no_hp']}) \u00b7 ${c['kode_order']} \u00b7 ${c['kode_akun']} \u00b7 ${fmtDate(c['created_at'])}',
            style: const TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 4),
        Text(asStr(c['deskripsi']), style: const TextStyle(fontSize: 13)),
        if (asStr(c['tanggapan']).isNotEmpty)
          InfoBanner('Tanggapan${c['ditangani_oleh'] != null ? ' (${c['ditangani_oleh']})' : ''}: ${c['tanggapan']}',
              color: const Color(0xFFD1E7DD)),
        if (!done) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _status,
            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
            items: const [
              DropdownMenuItem(value: 'diproses', child: Text('diproses')),
              DropdownMenuItem(value: 'selesai', child: Text('selesai')),
            ],
            onChanged: (v) => setState(() => _status = v ?? _status),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _resp,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Tanggapan untuk pembeli', border: OutlineInputBorder(), isDense: true),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Simpan')),
        ],
      ]),
    );
  }
}
