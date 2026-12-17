/*
Commentary for this file

Role shell: one bottom navigation per role, replacing the per-role navbar of includes/header.php.
  customer: Katalog, Pesanan, Pembayaran, Komplain
  staff:    Dashboard, Verifikasi, Bayar Manual, Status Akun, Komplain
  owner:    Dashboard, Game, Akun Game, Staff, Laporan
Only the selected tab is built, so every tab change reloads its data (the same behaviour as loading a PHP page).
Each tab change also re-checks that the account is still active, like require_login() does on every request.
Staff and owner can open the public catalog from the app bar.
*/

import 'package:flutter/material.dart';

import '../state/session.dart';
import 'catalog_page.dart';
import 'customer_pages.dart';
import 'owner_pages.dart';
import 'staff_pages.dart';
import 'widgets.dart';

class _Tab {
  const _Tab(this.label, this.icon, this.page);
  final String label;
  final IconData icon;
  final Widget page;
}

List<_Tab> _tabsFor(String role) {
  switch (role) {
    case 'owner':
      return const [
        _Tab('Dashboard', Icons.dashboard_outlined, OwnerDashboard()),
        _Tab('Game', Icons.sports_esports_outlined, GamesPage()),
        _Tab('Akun Game', Icons.account_box_outlined, AccountsPage()),
        _Tab('Staff', Icons.group_outlined, UsersPage()),
        _Tab('Laporan', Icons.bar_chart_outlined, ReportPage()),
      ];
    case 'staff':
      return const [
        _Tab('Dashboard', Icons.dashboard_outlined, StaffDashboard()),
        _Tab('Verifikasi', Icons.fact_check_outlined, VerifyPage()),
        _Tab('Manual', Icons.point_of_sale_outlined, ManualPaymentPage()),
        _Tab('Status', Icons.toggle_on_outlined, AccountStatusPage()),
        _Tab('Komplain', Icons.support_agent_outlined, StaffComplaintsPage()),
      ];
    default:
      return const [
        _Tab('Katalog', Icons.storefront_outlined, CatalogPage()),
        _Tab('Pesanan', Icons.receipt_long_outlined, OrdersPage()),
        _Tab('Pembayaran', Icons.payments_outlined, PaymentPage()),
        _Tab('Komplain', Icons.report_problem_outlined, ComplaintPage()),
      ];
  }
}

class Shell extends StatelessWidget {
  const Shell({super.key});

  Future<void> _select(BuildContext context, int i) async {
    final ok = await session.revalidate();
    if (!ok) {
      if (context.mounted) toast(context, 'Akun Anda tidak aktif atau tidak ditemukan.', error: true);
      return;
    }
    shellTab.value = i;
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabsFor(session.role);
    return ValueListenableBuilder<int>(
      valueListenable: shellTab,
      builder: (context, raw, _) {
        final index = raw.clamp(0, tabs.length - 1);
        return Scaffold(
          appBar: AppBar(
            title: Row(children: [
              const YggaLogo(),
              const SizedBox(width: 10),
              StatusChip(session.role),
            ]),
            actions: [
              if (session.role != 'customer')
                IconButton(
                  tooltip: 'Katalog publik',
                  icon: const Icon(Icons.storefront_outlined),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(appBar: AppBar(title: const Text('Katalog')), body: const CatalogPage()),
                    ),
                  ),
                ),
              IconButton(
                tooltip: 'Keluar (${session.nama})',
                icon: const Icon(Icons.logout),
                onPressed: () async {
                  if (await confirmDialog(context, 'Keluar dari akun ${session.nama}?', ok: 'Keluar')) {
                    session.signOut();
                  }
                },
              ),
            ],
          ),
          body: tabs[index].page,
          bottomNavigationBar: NavigationBar(
            selectedIndex: index,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: (i) => _select(context, i),
            destinations: [for (final t in tabs) NavigationDestination(icon: Icon(t.icon), label: t.label)],
          ),
        );
      },
    );
  }
}
