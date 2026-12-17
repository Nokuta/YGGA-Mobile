/*
Commentary for this file

Owner screens, mapped from the owner/ folder of the PHP version:
- OwnerDashboard: revenue this month and in total, sold accounts, unpaid orders, stock per status, monthly revenue.
- GamesPage: game master data CRUD. A game that already has accounts cannot be deleted.
- AccountsPage and AccountFormPage: account CRUD with price, description, gallery photo and game credentials. The
  credentials are encrypted before storage and left blank on edit to keep the old ones. An account used by an order
  cannot be deleted.
- UsersPage: create and edit staff, deactivate or reactivate any non-owner user, delete staff without history.
- ReportPage: monthly report with a month switcher, paid transactions, revenue recap, stock and unpaid orders.
*/

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/format.dart';
import '../core/types.dart';
import '../data/repository.dart';
import '../state/session.dart';
import 'widgets.dart';

Widget _title(String t, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(children: [
        Expanded(child: Text(t, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600))),
        if (trailing != null) trailing,
      ]),
    );

Widget _stat(String label, String value, {String? note}) => Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            if (note != null) Text(note, style: const TextStyle(fontSize: 11, color: Colors.black45)),
          ]),
        ),
      ),
    );

class OwnerDashboard extends StatelessWidget {
  const OwnerDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return AsyncView<Row>(
      loader: repo.ownerDashboard,
      builder: (context, d, reload) {
        final stock = d['stock'] as Map<String, int>;
        final monthly = d['monthly'] as List<Row>;
        return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(12), children: [
          const Text('Dashboard Owner', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Row(children: [
            _stat('Pendapatan bulan ini', rupiah(asDouble(d['revenueMonth']))),
            _stat('Total pendapatan', rupiah(asDouble(d['revenueTotal']))),
          ]),
          Row(children: [
            _stat('Akun terjual', '${stock['terjual'] ?? 0}', note: 'dari ${d['totalAccounts']} akun'),
            _stat('Order belum dibayar', '${d['unpaidCount']}', note: rupiah(asDouble(d['unpaidValue']))),
          ]),
          const Padding(
            padding: EdgeInsets.only(top: 12, bottom: 4),
            child: Text('Stok akun per status', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          for (final s in const ['tersedia', 'dipesan', 'terjual', 'ditangguhkan'])
            Card(
              child: ListTile(dense: true, title: StatusChip(s), trailing: Text('${stock[s] ?? 0}', style: const TextStyle(fontWeight: FontWeight.bold))),
            ),
          const Padding(
            padding: EdgeInsets.only(top: 12, bottom: 4),
            child: Text('Pendapatan per bulan', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          if (monthly.isEmpty) const InfoBanner('Belum ada transaksi lunas.', color: Color(0xFFCFF4FC)),
          for (final m in monthly)
            Card(
              child: ListTile(
                dense: true,
                title: Text(asStr(m['bulan'])),
                subtitle: Text('${m['jumlah_transaksi']} transaksi'),
                trailing: Text(rupiah(asDouble(m['total_pendapatan'])), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(onPressed: () => shellTab.value = 4, child: const Text('Laporan lengkap')),
          ),
        ]);
      },
    );
  }
}

class GamesPage extends StatelessWidget {
  const GamesPage({super.key});

  Future<void> _form(BuildContext context, Future<void> Function() reload, [Row? g]) async {
    final id = g == null ? 0 : asInt(g['id']);
    final ok = await showFormDialog(
      context,
      title: id == 0 ? 'Tambah game' : 'Ubah game',
      fields: [
        FieldSpec('nama', 'Nama game', initial: asStr(g?['nama_game'])),
        FieldSpec('genre', 'Genre', initial: asStr(g?['genre'])),
        FieldSpec('platform', 'Platform', initial: asStr(g?['platform']), hint: 'Mobile / PC'),
      ],
      onSubmit: (v) async {
        try {
          await repo.saveGame(id: id, nama: v['nama'] ?? '', genre: v['genre'] ?? '', platform: v['platform'] ?? '');
          return null;
        } catch (e) {
          return errorText(e);
        }
      },
    );
    if (ok && context.mounted) {
      toast(context, id == 0 ? 'Game ditambahkan.' : 'Data game diperbarui.');
      await reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Row>>(
      loader: repo.gamesWithCount,
      builder: (context, games, reload) {
        return Stack(children: [
          ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 90), children: [
            _title('Kelola Data Game'),
            for (final g in games)
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: ListTile(
                  title: Text(asStr(g['nama_game'])),
                  subtitle: Text('${g['genre'] ?? '-'} \u00b7 ${g['platform']} \u00b7 ${g['jumlah_akun']} akun'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _form(context, reload, g)),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () async {
                        if (!await confirmDialog(context, 'Hapus game ${g['nama_game']}?', ok: 'Hapus')) return;
                        if (!context.mounted) return;
                        final ok = await guard(context, () async {
                          await repo.deleteGame(asInt(g['id']));
                          return 'Game dihapus.';
                        });
                        if (ok) await reload();
                      },
                    ),
                  ]),
                ),
              ),
          ]),
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              backgroundColor: kYellow,
              foregroundColor: Colors.black,
              onPressed: () => _form(context, reload),
              icon: const Icon(Icons.add),
              label: const Text('Tambah game'),
            ),
          ),
        ]);
      },
    );
  }
}

class AccountsPage extends StatelessWidget {
  const AccountsPage({super.key});

  Future<void> _open(BuildContext context, Future<void> Function() reload, int id) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AccountFormPage(editId: id)));
    if (context.mounted) await reload();
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Row>>(
      loader: repo.accountsForOwner,
      builder: (context, items, reload) {
        return Stack(children: [
          ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 90), children: [
            _title('Kelola Akun Game'),
            for (final a in items)
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                clipBehavior: Clip.antiAlias,
                child: Row(children: [
                  SizedBox(width: 90, child: AccountPhoto(file: a['foto'], aspect: 1)),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${a['kode_akun']} \u00b7 ${a['nama_game']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        Text(asStr(a['judul_listing']), style: const TextStyle(fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis),
                        Text(rupiah(asDouble(a['harga'])), style: const TextStyle(fontSize: 12, color: Colors.black54)),
                        const SizedBox(height: 4),
                        StatusChip(asStr(a['status'])),
                      ]),
                    ),
                  ),
                  Column(children: [
                    IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _open(context, reload, asInt(a['id']))),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () async {
                        if (!await confirmDialog(context, 'Hapus akun ${a['kode_akun']}?', ok: 'Hapus')) return;
                        if (!context.mounted) return;
                        final ok = await guard(context, () async {
                          await repo.deleteAccount(asInt(a['id']));
                          return 'Akun dihapus.';
                        });
                        if (ok) await reload();
                      },
                    ),
                  ]),
                ]),
              ),
          ]),
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              backgroundColor: kYellow,
              foregroundColor: Colors.black,
              onPressed: () => _open(context, reload, 0),
              icon: const Icon(Icons.add),
              label: const Text('Tambah akun'),
            ),
          ),
        ]);
      },
    );
  }
}

class AccountFormPage extends StatefulWidget {
  const AccountFormPage({super.key, required this.editId});
  final int editId;

  @override
  State<AccountFormPage> createState() => _AccountFormPageState();
}

class _AccountFormPageState extends State<AccountFormPage> {
  final _judul = TextEditingController();
  final _rank = TextEditingController();
  final _harga = TextEditingController();
  final _desk = TextEditingController();
  final _cu = TextEditingController();
  final _cp = TextEditingController();
  List<Row> _games = [];
  int? _gameId;
  Object? _currentPhoto;
  XFile? _photo;
  String? _error;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_judul, _rank, _harga, _desk, _cu, _cp]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final games = await repo.listGames();
    Row? a;
    if (widget.editId > 0) a = await repo.accountForEdit(widget.editId);
    if (!mounted) return;
    setState(() {
      _games = games;
      if (a != null) {
        _gameId = asInt(a['game_id']);
        _judul.text = asStr(a['judul_listing']);
        _rank.text = asStr(a['level_rank']);
        _harga.text = asDouble(a['harga']).round().toString();
        _desk.text = asStr(a['deskripsi']);
        _currentPhoto = a['foto'];
      }
      _loading = false;
    });
  }

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (x != null && mounted) setState(() => _photo = x);
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final msg = await repo.saveAccount(
        id: widget.editId,
        gameId: _gameId ?? 0,
        judul: _judul.text,
        rank: _rank.text,
        deskripsi: _desk.text,
        hargaRaw: _harga.text,
        foto: _photo,
        credUser: _cu.text,
        credPass: _cp.text,
      );
      if (!mounted) return;
      toast(context, msg);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _tf(TextEditingController c, String label, {int lines = 1, TextInputType? type, bool obscure = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          maxLines: obscure ? 1 : lines,
          keyboardType: type,
          obscureText: obscure,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.editId == 0 ? 'Tambah akun' : 'Ubah akun')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (_error != null) InfoBanner(_error!, color: const Color(0xFFF8D7DA)),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DropdownButtonFormField<int>(
                  value: _gameId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Game', border: OutlineInputBorder(), isDense: true),
                  items: [for (final g in _games) DropdownMenuItem<int>(value: asInt(g['id']), child: Text(asStr(g['nama_game'])))],
                  onChanged: (v) => setState(() => _gameId = v),
                ),
              ),
              _tf(_judul, 'Judul listing'),
              _tf(_rank, 'Level / rank'),
              _tf(_harga, 'Harga (Rp)', type: TextInputType.number),
              _tf(_desk, 'Deskripsi isi akun', lines: 4),
              if (_photo == null && _currentPhoto != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SizedBox(height: 120, child: AccountPhoto(file: _currentPhoto)),
                ),
              OutlinedButton.icon(
                onPressed: _pick,
                icon: const Icon(Icons.image_outlined),
                label: Text(_photo == null ? 'Pilih foto (JPG, PNG, WEBP, maks. 2 MB)' : _photo!.name, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(8)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    widget.editId == 0
                        ? 'Kredensial akun game (disimpan terenkripsi)'
                        : 'Kredensial akun game (disimpan terenkripsi). Kosongkan untuk mempertahankan yang lama.',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  _tf(_cu, 'Username'),
                  _tf(_cp, 'Password', obscure: true),
                ]),
              ),
              const SizedBox(height: 12),
              FilledButton(onPressed: _busy ? null : _save, child: const Text('Simpan')),
            ]),
    );
  }
}

class UsersPage extends StatelessWidget {
  const UsersPage({super.key});

  Future<void> _form(BuildContext context, Future<void> Function() reload, [Row? u]) async {
    final id = u == null ? 0 : asInt(u['id']);
    final ok = await showFormDialog(
      context,
      title: id == 0 ? 'Tambah staff' : 'Ubah staff',
      fields: [
        FieldSpec('nama', 'Nama lengkap', initial: asStr(u?['nama_lengkap'])),
        FieldSpec('email', 'Email', initial: asStr(u?['email']), keyboard: TextInputType.emailAddress),
        FieldSpec('hp', 'Nomor HP', initial: asStr(u?['no_hp']), keyboard: TextInputType.phone),
        FieldSpec('pass', id == 0 ? 'Password' : 'Password baru (opsional)', obscure: true),
      ],
      onSubmit: (v) async {
        try {
          await repo.saveStaff(id: id, nama: v['nama'] ?? '', email: v['email'] ?? '', hp: v['hp'] ?? '', pass: v['pass'] ?? '');
          return null;
        } catch (e) {
          return errorText(e);
        }
      },
    );
    if (ok && context.mounted) {
      toast(context, id == 0 ? 'Akun staff dibuat.' : 'Akun staff diperbarui.');
      await reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Row>>(
      loader: repo.allUsers,
      builder: (context, users, reload) {
        return Stack(children: [
          ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 90), children: [
            _title('Kelola Staff dan Pengguna'),
            for (final u in users)
              SectionCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(asStr(u['nama_lengkap']), style: const TextStyle(fontWeight: FontWeight.bold))),
                    StatusChip(asStr(u['role'])),
                    const SizedBox(width: 4),
                    StatusChip(asStr(u['status_akun'])),
                  ]),
                  Text('${u['email']} \u00b7 ${u['no_hp']}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  if (u['role'] != 'owner')
                    Wrap(spacing: 8, children: [
                      if (u['role'] == 'staff') TextButton(onPressed: () => _form(context, reload, u), child: const Text('Ubah')),
                      TextButton(
                        onPressed: () async {
                          final target = u['status_akun'] == 'aktif' ? 'nonaktif' : 'aktif';
                          final ok = await guard(context, () async {
                            await repo.setUserStatus(asInt(u['id']), target);
                            return 'Status akun diperbarui.';
                          });
                          if (ok) await reload();
                        },
                        child: Text(u['status_akun'] == 'aktif' ? 'Nonaktifkan' : 'Aktifkan'),
                      ),
                      if (u['role'] == 'staff')
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: Colors.red),
                          onPressed: () async {
                            if (!await confirmDialog(context, 'Hapus akun staff ${u['nama_lengkap']}?', ok: 'Hapus')) return;
                            if (!context.mounted) return;
                            final ok = await guard(context, () async {
                              await repo.deleteStaff(asInt(u['id']));
                              return 'Akun staff dihapus.';
                            });
                            if (ok) await reload();
                          },
                          child: const Text('Hapus'),
                        ),
                    ]),
                ]),
              ),
          ]),
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              backgroundColor: kYellow,
              foregroundColor: Colors.black,
              onPressed: () => _form(context, reload),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Tambah staff'),
            ),
          ),
        ]);
      },
    );
  }
}

class ReportPage extends StatefulWidget {
  const ReportPage({super.key});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  String _month = currentMonthKey();

  @override
  Widget build(BuildContext context) {
    return AsyncView<Row>(
      key: ValueKey(_month),
      loader: () => repo.report(_month),
      builder: (context, d, reload) {
        final stock = d['stock'] as Map<String, int>;
        final detail = d['detail'] as List<Row>;
        final recap = d['recap'] as List<Row>;
        final unpaid = d['unpaid'] as List<Row>;
        return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 24), children: [
          _title('Laporan Bisnis'),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => _month = shiftMonth(_month, -1))),
            Text(monthLabel(_month), style: const TextStyle(fontWeight: FontWeight.w600)),
            IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => _month = shiftMonth(_month, 1))),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(children: [
              Row(children: [
                _stat('Pendapatan $_month', rupiah(asDouble(d['total']))),
                _stat('Akun terjual $_month', '${d['jumlah']}'),
              ]),
              Row(children: [
                _stat('Stok tersedia', '${stock['tersedia'] ?? 0}'),
                _stat('Order belum dibayar', '${unpaid.length}'),
              ]),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Transaksi lunas bulan $_month', style: Theme.of(context).textTheme.titleSmall),
          ),
          if (detail.isEmpty) const InfoBanner('Tidak ada transaksi pada bulan ini.', color: Color(0xFFCFF4FC)),
          for (final t in detail)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ListTile(
                dense: true,
                title: Text('${t['kode_order']} \u00b7 ${t['nama_lengkap']}'),
                subtitle: Text('${t['kode_akun']} \u00b7 ${t['nama_game']}\n${fmtDate(t['verified_at'])} \u00b7 ${statusLabel(asStr(t['metode']))} \u00b7 ${t['petugas'] ?? '-'}'),
                isThreeLine: true,
                trailing: Text(rupiah(asDouble(t['nominal'])), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Rekap pendapatan bulanan', style: Theme.of(context).textTheme.titleSmall),
          ),
          for (final r in recap)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ListTile(
                dense: true,
                onTap: () => setState(() => _month = asStr(r['bulan'])),
                title: Text(asStr(r['bulan'])),
                subtitle: Text('${r['jumlah_transaksi']} transaksi'),
                trailing: Text(rupiah(asDouble(r['total_pendapatan'])), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Order belum dibayar', style: Theme.of(context).textTheme.titleSmall),
          ),
          if (unpaid.isEmpty) const InfoBanner('Tidak ada order yang belum dibayar.', color: Color(0xFFCFF4FC)),
          for (final o in unpaid)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ListTile(
                dense: true,
                title: Text('${o['kode_order']} \u00b7 ${o['nama_lengkap']}'),
                subtitle: Text('${o['kode_akun']} \u00b7 batas ${fmtDate(o['batas_bayar'])}'),
                trailing: Text(rupiah(asDouble(o['harga_saat_beli'])), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
        ]);
      },
    );
  }
}
