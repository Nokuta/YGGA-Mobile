/*
Commentary for this file

Local SQLite database that mirrors database/db_ygga.sql: the same six tables (users, games, game_accounts, orders,
payments, complaints), the same columns, the same enum values (as CHECK constraints) and ON DELETE RESTRICT on every
foreign key. Differences forced by SQLite: INTEGER PRIMARY KEY AUTOINCREMENT instead of AUTO_INCREMENT, REAL instead
of DECIMAL(12,2), and TEXT dates.

Seed data copies the sample rows of the PHP script (same users, games, ten accounts, three orders, three payments and
one complaint). Dates are relative to the first launch. Seed login accounts:
  owner@ygga.test    / Owner123!
  staff@ygga.test    / Staff123!
  customer@ygga.test / Customer123!   (dewi@ygga.test too; rizky@ygga.test is deactivated)
The game credentials of the seed accounts are invented because the originals were encrypted in the SQL dump.
*/

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/format.dart';
import '../core/security.dart';

const List<String> _schema = [
  '''
CREATE TABLE users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  nama_lengkap TEXT NOT NULL,
  email TEXT NOT NULL COLLATE NOCASE UNIQUE,
  no_hp TEXT NOT NULL,
  password TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'customer' CHECK (role IN ('owner','staff','customer')),
  status_akun TEXT NOT NULL DEFAULT 'aktif' CHECK (status_akun IN ('aktif','nonaktif')),
  created_at TEXT NOT NULL
)''',
  '''
CREATE TABLE games (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  nama_game TEXT NOT NULL UNIQUE,
  genre TEXT,
  platform TEXT NOT NULL,
  created_at TEXT NOT NULL
)''',
  '''
CREATE TABLE game_accounts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  kode_akun TEXT NOT NULL UNIQUE,
  game_id INTEGER NOT NULL,
  judul_listing TEXT NOT NULL,
  level_rank TEXT,
  deskripsi TEXT,
  harga REAL NOT NULL,
  foto TEXT,
  kredensial_enc TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'tersedia' CHECK (status IN ('tersedia','dipesan','terjual','ditangguhkan')),
  created_at TEXT NOT NULL,
  FOREIGN KEY (game_id) REFERENCES games (id) ON DELETE RESTRICT ON UPDATE CASCADE
)''',
  '''
CREATE TABLE orders (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  kode_order TEXT NOT NULL UNIQUE,
  user_id INTEGER NOT NULL,
  account_id INTEGER NOT NULL,
  harga_saat_beli REAL NOT NULL,
  tanggal_order TEXT NOT NULL,
  batas_bayar TEXT NOT NULL,
  status_order TEXT NOT NULL DEFAULT 'pending' CHECK (status_order IN ('pending','lunas','selesai','batal')),
  FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE RESTRICT ON UPDATE CASCADE,
  FOREIGN KEY (account_id) REFERENCES game_accounts (id) ON DELETE RESTRICT ON UPDATE CASCADE
)''',
  '''
CREATE TABLE payments (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  order_id INTEGER NOT NULL,
  tanggal_bayar TEXT NOT NULL,
  metode TEXT NOT NULL CHECK (metode IN ('transfer_bank','qris','ewallet')),
  nominal REAL NOT NULL,
  bukti_transfer TEXT,
  status_bayar TEXT NOT NULL DEFAULT 'menunggu_verifikasi' CHECK (status_bayar IN ('menunggu_verifikasi','lunas','ditolak')),
  catatan_verifikasi TEXT,
  verified_by INTEGER,
  verified_at TEXT,
  FOREIGN KEY (order_id) REFERENCES orders (id) ON DELETE RESTRICT ON UPDATE CASCADE,
  FOREIGN KEY (verified_by) REFERENCES users (id) ON DELETE RESTRICT ON UPDATE CASCADE
)''',
  '''
CREATE TABLE complaints (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL,
  order_id INTEGER NOT NULL,
  judul_keluhan TEXT NOT NULL,
  deskripsi TEXT NOT NULL,
  status_keluhan TEXT NOT NULL DEFAULT 'menunggu' CHECK (status_keluhan IN ('menunggu','diproses','selesai')),
  tanggapan TEXT,
  handled_by INTEGER,
  created_at TEXT NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE RESTRICT ON UPDATE CASCADE,
  FOREIGN KEY (order_id) REFERENCES orders (id) ON DELETE RESTRICT ON UPDATE CASCADE,
  FOREIGN KEY (handled_by) REFERENCES users (id) ON DELETE RESTRICT ON UPDATE CASCADE
)''',
  'CREATE INDEX idx_accounts_status ON game_accounts (status)',
  'CREATE INDEX idx_orders_status ON orders (status_order)',
  'CREATE INDEX idx_payments_status ON payments (status_bayar)',
  'CREATE INDEX idx_complaints_status ON complaints (status_keluhan)',
];

Future<Database> openYggaDb() async {
  final dir = await getDatabasesPath();
  return openDatabase(
    p.join(dir, 'ygga.db'),
    version: 1,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, version) async {
      for (final statement in _schema) {
        await db.execute(statement);
      }
      await _seed(db);
    },
  );
}

Future<void> _seed(Database db) async {
  final now = DateTime.now();
  String ago({int days = 0, int hours = 0, int minutes = 0}) =>
      toDb(now.subtract(Duration(days: days, hours: hours, minutes: minutes)));
  String ahead(int hours) => toDb(now.add(Duration(hours: hours)));

  final ownerHash = hashPassword('Owner123!');
  final staffHash = hashPassword('Staff123!');
  final customerHash = hashPassword('Customer123!');

  final b = db.batch();

  final users = [
    [1, 'Yang Pemilik', 'owner@ygga.test', '081200000001', ownerHash, 'owner', 'aktif', 60],
    [2, 'Sari Kasir', 'staff@ygga.test', '081200000002', staffHash, 'staff', 'aktif', 55],
    [3, 'Budi Pembeli', 'customer@ygga.test', '081200000003', customerHash, 'customer', 'aktif', 30],
    [4, 'Dewi Gamer', 'dewi@ygga.test', '081200000004', customerHash, 'customer', 'aktif', 20],
    [5, 'Rizky Nonaktif', 'rizky@ygga.test', '081200000005', customerHash, 'customer', 'nonaktif', 15],
  ];
  for (final u in users) {
    b.insert('users', {
      'id': u[0], 'nama_lengkap': u[1], 'email': u[2], 'no_hp': u[3], 'password': u[4],
      'role': u[5], 'status_akun': u[6], 'created_at': ago(days: u[7] as int),
    });
  }

  final games = [
    [1, 'Mobile Legends', 'MOBA', 'Mobile'],
    [2, 'Genshin Impact', 'Action RPG', 'Mobile / PC'],
    [3, 'Valorant', 'FPS', 'PC'],
    [4, 'PUBG Mobile', 'Battle Royale', 'Mobile'],
    [5, 'Free Fire', 'Battle Royale', 'Mobile'],
  ];
  for (final g in games) {
    b.insert('games', {'id': g[0], 'nama_game': g[1], 'genre': g[2], 'platform': g[3], 'created_at': ago(days: 60)});
  }

  final accounts = [
    [1, 'YGGA-0001', 1, 'Mobile Legends Mythical Glory 120 Skin', 'Mythical Glory',
      'Mythical Glory, 120 skin termasuk 8 skin Epic dan 3 skin Legend. 85 hero. Emblem Tier 3 lengkap. Akun bersih, belum pernah di-banned.',
      1850000.0, 'tersedia', 'mlbb_mythic01', 'Myth#Glory1850'],
    [2, 'YGGA-0002', 1, 'Mobile Legends Epic Starter 40 Skin', 'Epic II',
      'Epic II, 40 skin, 60 hero. Cocok untuk pemain baru yang ingin langsung rank tinggi.',
      450000.0, 'tersedia', 'mlbb_epic02', 'Epic#Starter450'],
    [3, 'YGGA-0003', 2, 'Genshin Impact AR 58 Karakter 5 Bintang', 'AR 58',
      'AR 58, 9 karakter bintang 5 (Raiden, Zhongli, Nahida), 4 senjata signature. Primogem 12.000.',
      3200000.0, 'tersedia', 'genshin_ar58', 'Gen#AR58x3200'],
    [4, 'YGGA-0004', 2, 'Genshin Impact AR 45 Starter', 'AR 45',
      'AR 45, 4 karakter bintang 5, region Mondstadt hingga Sumeru terbuka.',
      950000.0, 'dipesan', 'genshin_ar45', 'Gen#AR45x950'],
    [5, 'YGGA-0005', 3, 'Valorant Immortal Full Skin Vandal', 'Immortal 2',
      'Immortal 2, 25 skin termasuk Reaver Vandal dan Prime Phantom. Region Asia Tenggara.',
      2750000.0, 'tersedia', 'val_immortal5', 'Val#Immo2750'],
    [6, 'YGGA-0006', 3, 'Valorant Gold Akun Starter', 'Gold 3',
      'Gold 3, 12 skin, 14 agent terbuka. Akun siap rank.',
      600000.0, 'terjual', 'val_gold88', 'Val#Gold600'],
    [7, 'YGGA-0007', 4, 'PUBG Mobile Conqueror Season Lalu', 'Conqueror',
      'Conqueror season lalu, 60 outfit, skin senjata Glacier M416 lengkap.',
      2100000.0, 'tersedia', 'pubg_conq07', 'Pubg#Conq2100'],
    [8, 'YGGA-0008', 4, 'PUBG Mobile Ace Master 30 Outfit', 'Ace Master',
      'Ace Master, 30 outfit, 5 skin senjata upgrade level 7.',
      780000.0, 'ditangguhkan', 'pubg_ace08', 'Pubg#Ace780'],
    [9, 'YGGA-0009', 5, 'Free Fire Grandmaster 80 Bundle', 'Grandmaster',
      'Grandmaster, 80 bundle, evo gun lengkap, 12 karakter maksimal.',
      1300000.0, 'terjual', 'ff_grand09', 'Ff#Grand1300'],
    [10, 'YGGA-0010', 5, 'Free Fire Heroic Starter', 'Heroic',
      'Heroic, 35 bundle, diamond 2.000, pet Falco level 5.',
      520000.0, 'tersedia', 'ff_heroic10', 'Ff#Hero520'],
  ];
  for (final a in accounts) {
    b.insert('game_accounts', {
      'id': a[0], 'kode_akun': a[1], 'game_id': a[2], 'judul_listing': a[3], 'level_rank': a[4],
      'deskripsi': a[5], 'harga': a[6], 'foto': null,
      'kredensial_enc': encryptCredentials(a[8] as String, a[9] as String),
      'status': a[7], 'created_at': ago(days: 50),
    });
  }

  b.insert('orders', {
    'id': 1, 'kode_order': 'ORD-SEED-0001', 'user_id': 3, 'account_id': 6, 'harga_saat_beli': 600000.0,
    'tanggal_order': ago(days: 10), 'batas_bayar': ago(days: 9), 'status_order': 'selesai',
  });
  b.insert('orders', {
    'id': 2, 'kode_order': 'ORD-SEED-0002', 'user_id': 4, 'account_id': 9, 'harga_saat_beli': 1300000.0,
    'tanggal_order': ago(days: 2), 'batas_bayar': ago(days: 1), 'status_order': 'lunas',
  });
  b.insert('orders', {
    'id': 3, 'kode_order': 'ORD-SEED-0003', 'user_id': 3, 'account_id': 4, 'harga_saat_beli': 950000.0,
    'tanggal_order': ago(hours: 1), 'batas_bayar': ahead(23), 'status_order': 'pending',
  });

  b.insert('payments', {
    'id': 1, 'order_id': 1, 'tanggal_bayar': ago(days: 10), 'metode': 'transfer_bank', 'nominal': 600000.0,
    'bukti_transfer': null, 'status_bayar': 'lunas', 'catatan_verifikasi': 'Bukti sesuai',
    'verified_by': 2, 'verified_at': ago(days: 10),
  });
  b.insert('payments', {
    'id': 2, 'order_id': 2, 'tanggal_bayar': ago(days: 2), 'metode': 'qris', 'nominal': 1300000.0,
    'bukti_transfer': null, 'status_bayar': 'lunas', 'catatan_verifikasi': 'Bukti sesuai',
    'verified_by': 2, 'verified_at': ago(days: 2),
  });
  b.insert('payments', {
    'id': 3, 'order_id': 3, 'tanggal_bayar': ago(minutes: 30), 'metode': 'ewallet', 'nominal': 950000.0,
    'bukti_transfer': null, 'status_bayar': 'menunggu_verifikasi', 'catatan_verifikasi': null,
    'verified_by': null, 'verified_at': null,
  });

  b.insert('complaints', {
    'id': 1, 'user_id': 4, 'order_id': 2, 'judul_keluhan': 'Skin tidak lengkap',
    'deskripsi': 'Jumlah bundle yang tampil di akun kurang dari deskripsi listing.',
    'status_keluhan': 'menunggu', 'tanggapan': null, 'handled_by': null, 'created_at': ago(days: 1),
  });

  await b.commit(noResult: true);
}
