/*
Commentary for this file

Public catalog (index.php) and account detail (detail.php), plus PublicHome, the screen guests see before login.
- CatalogPage: game filter, keyword search (title, rank, description), only accounts with status tersedia.
- DetailPage: photo, description and price. The buy button follows the same rules as the web page: guests are asked to
  log in, customers can buy, staff and owner only see a notice, and unavailable accounts show a message. Buying creates
  the order in a transaction and then moves the customer to the Pembayaran tab.
*/

import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../core/format.dart';
import '../core/types.dart';
import '../data/repository.dart';
import '../state/session.dart';
import 'auth_pages.dart';
import 'widgets.dart';

class PublicHome extends StatelessWidget {
  const PublicHome({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const YggaLogo(),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LoginPage())),
            child: const Text('Login', style: TextStyle(color: Colors.white)),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              style: yellowButton,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RegisterPage())),
              child: const Text('Daftar'),
            ),
          ),
        ],
      ),
      body: const CatalogPage(),
    );
  }
}

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  List<Row> _games = [];
  int _gameId = 0;
  String _q = '';
  final _qCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    repo.listGames().then((g) {
      if (mounted) setState(() => _games = g);
    });
  }

  @override
  void dispose() {
    _qCtrl.dispose();
    super.dispose();
  }

  void _apply() => setState(() => _q = _qCtrl.text.trim());

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: kDark, borderRadius: BorderRadius.circular(12)),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Katalog Akun Game YGGA', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          SizedBox(height: 4),
          Text('Yang Gamer Gamer Aja. Akun pilihan, satu akun untuk satu pembeli.',
              style: TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(children: [
          DropdownButtonFormField<int>(
            value: _gameId,
            isExpanded: true,
            decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem<int>(value: 0, child: Text('Semua game')),
              for (final g in _games) DropdownMenuItem<int>(value: asInt(g['id']), child: Text(asStr(g['nama_game']))),
            ],
            onChanged: (v) => setState(() => _gameId = v ?? 0),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _qCtrl,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _apply(),
            decoration: InputDecoration(
              hintText: 'Cari judul, rank, atau isi akun',
              isDense: true,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: _apply),
            ),
          ),
        ]),
      ),
      Expanded(
        child: AsyncView<List<Row>>(
          key: ValueKey('$_gameId|$_q'),
          loader: () => repo.catalog(gameId: _gameId, q: _q),
          builder: (context, items, reload) {
            if (items.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [InfoBanner('Tidak ada akun tersedia yang sesuai dengan pencarian Anda.', color: Color(0xFFCFF4FC))],
              );
            }
            return ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 6, bottom: 16),
              itemCount: items.length,
              itemBuilder: (context, i) => _AccountCard(item: items[i], onBack: reload),
            );
          },
        ),
      ),
    ]);
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.item, required this.onBack});
  final Row item;
  final Future<void> Function() onBack;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => DetailPage(accountId: asInt(item['id']))),
          );
          if (context.mounted) await onBack();
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AccountPhoto(file: item['foto']),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${item['kode_akun']} \u00b7 ${item['nama_game']} (${item['platform']})',
                  style: const TextStyle(fontSize: 12, color: Colors.black54)),
              const SizedBox(height: 4),
              Text(asStr(item['judul_listing']), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: kDark, borderRadius: BorderRadius.circular(10)),
                child: Text(asStr(item['level_rank']).isEmpty ? '-' : asStr(item['level_rank']),
                    style: const TextStyle(color: Colors.white, fontSize: 11)),
              ),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(rupiah(asDouble(item['harga'])),
                    style: const TextStyle(color: Color(0xFF198754), fontWeight: FontWeight.bold, fontSize: 15)),
                FilledButton(
                  style: yellowButton,
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => DetailPage(accountId: asInt(item['id']))),
                    );
                    if (context.mounted) await onBack();
                  },
                  child: const Text('Lihat detail'),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class DetailPage extends StatelessWidget {
  const DetailPage({super.key, required this.accountId});
  final int accountId;

  Future<void> _buy(BuildContext context, Row a) async {
    final ok = await confirmDialog(
      context,
      'Buat order untuk ${a['judul_listing']} seharga ${rupiah(asDouble(a['harga']))}? '
      'Pembayaran harus diselesaikan dalam $orderPaymentHours jam.',
      ok: 'Buat order',
    );
    if (!ok || !context.mounted) return;
    int? orderId;
    final done = await guard(context, () async {
      orderId = await repo.createOrder(asInt(a['id']));
      return 'Order berhasil dibuat. Selesaikan pembayaran dalam $orderPaymentHours jam.';
    });
    if (done && context.mounted) {
      focusOrderId.value = orderId;
      shellTab.value = 2;
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  Widget _buySection(BuildContext context, Row a) {
    if (a['status'] != 'tersedia') {
      return const InfoBanner('Akun ini sedang tidak tersedia.', color: Color(0xFFE2E3E5));
    }
    if (!session.loggedIn) {
      return FilledButton(
        style: yellowButton,
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LoginPage())),
        child: const Text('Login untuk membeli'),
      );
    }
    if (session.role == 'customer') {
      return SizedBox(
        width: double.infinity,
        child: FilledButton(style: yellowButton, onPressed: () => _buy(context, a), child: const Text('Beli')),
      );
    }
    return const InfoBanner('Hanya akun customer yang dapat membeli.', color: Color(0xFFE2E3E5));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Detail akun')),
      body: AsyncView<Row?>(
        loader: () => repo.accountDetail(accountId),
        builder: (context, a, reload) {
          if (a == null) {
            return ListView(children: const [InfoBanner('Akun tidak ditemukan.')]);
          }
          return ListenableBuilder(
            listenable: session,
            builder: (context, _) => ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
              AccountPhoto(file: a['foto'], aspect: 4 / 3),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${a['kode_akun']} \u00b7 ${a['nama_game']} \u00b7 ${a['platform']}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  const SizedBox(height: 4),
                  Text(asStr(a['judul_listing']), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: kDark, borderRadius: BorderRadius.circular(10)),
                      child: Text(asStr(a['level_rank']).isEmpty ? '-' : asStr(a['level_rank']),
                          style: const TextStyle(color: Colors.white, fontSize: 11)),
                    ),
                    const SizedBox(width: 6),
                    StatusChip(asStr(a['status'])),
                  ]),
                  const SizedBox(height: 10),
                  Text(rupiah(asDouble(a['harga'])),
                      style: const TextStyle(fontSize: 22, color: Color(0xFF198754), fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  const Text('Deskripsi isi akun', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(asStr(a['deskripsi']).isEmpty ? '-' : asStr(a['deskripsi'])),
                  const SizedBox(height: 20),
                  _buySection(context, a),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}
