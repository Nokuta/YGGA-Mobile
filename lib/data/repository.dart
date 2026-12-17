/*
Commentary for this file

Single data layer replacing every PHP page's SQL and business rules. Method groups:
- Session and access control: setActor() and _need() replace require_role(); every protected method checks the
  signed-in role before touching data, so the role separation does not depend on the UI alone.
- Public: login, register, catalog, accountDetail, listGames. catalog() and others call expireOrders() first, which
  replaces expire_orders() (orders past batas_bayar become batal and the account returns to tersedia).
- Customer: createOrder (transaction, status dipesan), pendingOrders, uploadProof, myOrders (credentials are decrypted
  only for lunas or selesai), cancelOrder, confirmDone, eligibleOrders, createComplaint, myComplaints.
- Staff: staffDashboard, queue, approvePayment, rejectPayment (both transactional), manualOrders, manualPayment,
  receipt, accountsForStatus, toggleAccountStatus, allComplaints, updateComplaint.
- Owner: ownerDashboard, games CRUD, accounts CRUD with photo and encrypted credentials, users and staff management,
  report for a month.
sqflite serialises transactions, which gives the same effect as SELECT ... FOR UPDATE in the PHP version.
Every query uses bound parameters (the equivalent of PDO prepared statements).
*/

import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../core/constants.dart';
import '../core/format.dart';
import '../core/security.dart';
import '../core/types.dart';
import 'db.dart';

final RegExp _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final RegExp _phoneRe = RegExp(r'^[0-9+][0-9\s\-]{7,18}$');

bool _isForeignKeyError(DatabaseException e) => e.toString().toUpperCase().contains('FOREIGN KEY');

class Repo {
  late Database db;
  late Directory uploadsDir;
  Row? _actor;

  Future<void> init() async {
    db = await openYggaDb();
    final docs = await getApplicationDocumentsDirectory();
    uploadsDir = Directory(p.join(docs.path, 'uploads'));
    await Directory(p.join(uploadsDir.path, 'akun')).create(recursive: true);
    await Directory(p.join(uploadsDir.path, 'bukti')).create(recursive: true);
  }

  void setActor(Row? user) => _actor = user;

  int _need(List<String> roles) {
    final a = _actor;
    if (a == null || !roles.contains(a['role'])) {
      throw AppException('Akses ditolak. Anda tidak memiliki hak akses ke fitur ini.');
    }
    return asInt(a['id']);
  }

  Future<int> _count(String sql, [List<Object?>? args]) async =>
      Sqflite.firstIntValue(await db.rawQuery(sql, args)) ?? 0;

  Future<String> _nextCode(DatabaseExecutor ex, String table, String column, String prefix) async {
    final rows = await ex.rawQuery('SELECT MAX($column) AS m FROM $table WHERE $column LIKE ?', ['$prefix%']);
    final max = rows.first['m'] as String?;
    final number = max == null ? 1 : int.parse(max.substring(prefix.length)) + 1;
    return '$prefix${number.toString().padLeft(4, '0')}';
  }

  File? uploadFile(String sub, Object? name) {
    final n = name?.toString();
    if (n == null || n.isEmpty) return null;
    final f = File(p.join(uploadsDir.path, sub, p.basename(n)));
    return f.existsSync() ? f : null;
  }

  Future<String> saveImage(XFile picked, String sub) async {
    final ext = await validateImage(picked.name, picked.path);
    final name = '${randomHex(16)}.$ext';
    await File(picked.path).copy(p.join(uploadsDir.path, sub, name));
    return name;
  }

  void deleteUpload(String sub, Object? name) {
    final f = uploadFile(sub, name);
    try {
      f?.deleteSync();
    } catch (_) {}
  }

  Future<int> expireOrders() async {
    return db.transaction<int>((txn) async {
      final rows = await txn.rawQuery(
        "SELECT o.id, o.account_id FROM orders o "
        "WHERE o.status_order = 'pending' AND o.batas_bayar < ? "
        "AND NOT EXISTS (SELECT 1 FROM payments p WHERE p.order_id = o.id AND p.status_bayar = 'menunggu_verifikasi')",
        [toDb(DateTime.now())],
      );
      for (final r in rows) {
        await txn.rawUpdate("UPDATE orders SET status_order = 'batal' WHERE id = ? AND status_order = 'pending'", [r['id']]);
        await txn.rawUpdate("UPDATE game_accounts SET status = 'tersedia' WHERE id = ? AND status = 'dipesan'", [r['account_id']]);
      }
      return rows.length;
    });
  }

  Future<Row> login(String email, String password) async {
    final e = email.trim();
    if (e.isEmpty || password.isEmpty) {
      throw AppException('Email dan password wajib diisi.');
    }
    final rows = await db.rawQuery(
      'SELECT id, nama_lengkap, password, role, status_akun FROM users WHERE email = ?',
      [e],
    );
    if (rows.isEmpty || !verifyPassword(password, rows.first['password'] as String)) {
      throw AppException('Email atau password salah.');
    }
    if (rows.first['status_akun'] != 'aktif') {
      throw AppException('Akun Anda nonaktif. Hubungi pemilik untuk mengaktifkan kembali.');
    }
    return {
      'id': rows.first['id'],
      'nama': rows.first['nama_lengkap'],
      'role': rows.first['role'],
    };
  }

  Future<bool> isUserActive(int id) async {
    final rows = await db.rawQuery('SELECT status_akun, role FROM users WHERE id = ?', [id]);
    if (rows.isEmpty || rows.first['status_akun'] != 'aktif') return false;
    final a = _actor;
    if (a != null && a['role'] != rows.first['role']) {
      a['role'] = rows.first['role'];
    }
    return true;
  }

  Future<void> register({
    required String nama,
    required String email,
    required String noHp,
    required String password,
    required String confirm,
  }) async {
    final errors = <String>[];
    final n = nama.trim();
    final e = email.trim();
    final h = noHp.trim();
    if (n.isEmpty || n.length > 100) errors.add('Nama lengkap wajib diisi (maksimal 100 karakter).');
    if (!_emailRe.hasMatch(e) || e.length > 100) errors.add('Format email tidak valid.');
    if (!_phoneRe.hasMatch(h)) errors.add('Nomor HP tidak valid (8 sampai 20 digit).');
    if (password.length < 8) errors.add('Password minimal 8 karakter.');
    if (password != confirm) errors.add('Konfirmasi password tidak sama.');
    if (errors.isEmpty) {
      final dup = await db.rawQuery('SELECT id FROM users WHERE email = ?', [e]);
      if (dup.isNotEmpty) errors.add('Email sudah digunakan. Gunakan email lain atau login.');
    }
    if (errors.isNotEmpty) throw AppException(errors.join('\n'));
    await db.insert('users', {
      'nama_lengkap': n,
      'email': e,
      'no_hp': h,
      'password': hashPassword(password),
      'role': 'customer',
      'status_akun': 'aktif',
      'created_at': toDb(DateTime.now()),
    });
  }

  Future<List<Row>> listGames() => db.rawQuery('SELECT id, nama_game FROM games ORDER BY nama_game');

  Future<List<Row>> catalog({int gameId = 0, String q = ''}) async {
    await expireOrders();
    final where = StringBuffer("a.status = 'tersedia'");
    final args = <Object?>[];
    if (gameId > 0) {
      where.write(' AND g.id = ?');
      args.add(gameId);
    }
    final term = q.trim();
    if (term.isNotEmpty) {
      where.write(
        " AND (a.judul_listing LIKE ? ESCAPE '\\' OR a.level_rank LIKE ? ESCAPE '\\' OR a.deskripsi LIKE ? ESCAPE '\\')",
      );
      final like = '%${term.replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_')}%';
      args.addAll([like, like, like]);
    }
    return db.rawQuery(
      'SELECT a.id, a.kode_akun, a.judul_listing, a.level_rank, a.harga, a.foto, g.nama_game, g.platform '
      'FROM game_accounts a JOIN games g ON g.id = a.game_id '
      'WHERE $where ORDER BY a.created_at DESC, a.id DESC',
      args,
    );
  }

  Future<Row?> accountDetail(int id) async {
    await expireOrders();
    final rows = await db.rawQuery(
      'SELECT a.id, a.kode_akun, a.judul_listing, a.level_rank, a.deskripsi, a.harga, a.foto, a.status, '
      'g.nama_game, g.platform, g.genre '
      'FROM game_accounts a JOIN games g ON g.id = a.game_id WHERE a.id = ?',
      [id],
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> createOrder(int accountId) async {
    final userId = _need(['customer']);
    await expireOrders();
    return db.transaction<int>((txn) async {
      final acc = await txn.rawQuery('SELECT id, harga, status FROM game_accounts WHERE id = ?', [accountId]);
      if (acc.isEmpty || acc.first['status'] != 'tersedia') {
        throw AppException('Pesanan ditolak: akun sudah tidak tersedia.');
      }
      final now = DateTime.now();
      final code = await _nextCode(txn, 'orders', 'kode_order', 'ORD-${ymd(now)}-');
      final id = await txn.insert('orders', {
        'kode_order': code,
        'user_id': userId,
        'account_id': accountId,
        'harga_saat_beli': acc.first['harga'],
        'tanggal_order': toDb(now),
        'batas_bayar': toDb(now.add(const Duration(hours: orderPaymentHours))),
        'status_order': 'pending',
      });
      await txn.rawUpdate("UPDATE game_accounts SET status = 'dipesan' WHERE id = ?", [accountId]);
      return id;
    });
  }

  Future<List<Row>> pendingOrders() async {
    final uid = _need(['customer']);
    await expireOrders();
    return db.rawQuery(
      "SELECT o.id, o.kode_order, o.harga_saat_beli, o.batas_bayar, a.kode_akun, a.judul_listing, "
      "(SELECT COUNT(*) FROM payments p WHERE p.order_id = o.id AND p.status_bayar = 'menunggu_verifikasi') AS menunggu, "
      "(SELECT p.catatan_verifikasi FROM payments p WHERE p.order_id = o.id AND p.status_bayar = 'ditolak' ORDER BY p.id DESC LIMIT 1) AS catatan_tolak "
      "FROM orders o JOIN game_accounts a ON a.id = o.account_id "
      "WHERE o.user_id = ? AND o.status_order = 'pending' ORDER BY o.batas_bayar ASC",
      [uid],
    );
  }

  Future<void> uploadProof({required int orderId, required String metode, required XFile? file}) async {
    final uid = _need(['customer']);
    await expireOrders();
    final rows = await db.rawQuery(
      'SELECT id, harga_saat_beli, status_order, batas_bayar FROM orders WHERE id = ? AND user_id = ?',
      [orderId, uid],
    );
    if (rows.isEmpty) throw AppException('Pesanan tidak ditemukan.');
    final order = rows.first;
    if (order['status_order'] != 'pending' || (order['batas_bayar'] as String).compareTo(toDb(DateTime.now())) < 0) {
      throw AppException('Order ini tidak dapat dibayar lagi (sudah lunas, dibatalkan, atau melewati batas bayar).');
    }
    final waiting = await _count(
      "SELECT COUNT(*) FROM payments WHERE order_id = ? AND status_bayar = 'menunggu_verifikasi'",
      [orderId],
    );
    if (waiting > 0) throw AppException('Bukti pembayaran Anda sedang menunggu verifikasi staff.');
    if (!paymentMethods.contains(metode)) throw AppException('Metode pembayaran tidak valid.');
    if (file == null) throw AppException('Berkas belum dipilih.');
    final saved = await saveImage(file, 'bukti');
    await db.insert('payments', {
      'order_id': orderId,
      'tanggal_bayar': toDb(DateTime.now()),
      'metode': metode,
      'nominal': order['harga_saat_beli'],
      'bukti_transfer': saved,
      'status_bayar': 'menunggu_verifikasi',
    });
  }

  Future<List<Row>> myOrders() async {
    final uid = _need(['customer']);
    await expireOrders();
    final rows = await db.rawQuery(
      'SELECT o.id, o.kode_order, o.harga_saat_beli, o.tanggal_order, o.batas_bayar, o.status_order, '
      'a.kode_akun, a.judul_listing, a.kredensial_enc, g.nama_game, '
      '(SELECT p.status_bayar FROM payments p WHERE p.order_id = o.id ORDER BY p.id DESC LIMIT 1) AS status_bayar, '
      '(SELECT p.catatan_verifikasi FROM payments p WHERE p.order_id = o.id ORDER BY p.id DESC LIMIT 1) AS catatan, '
      "(SELECT MAX(p.verified_at) FROM payments p WHERE p.order_id = o.id AND p.status_bayar = 'lunas') AS verified_at "
      'FROM orders o JOIN game_accounts a ON a.id = o.account_id JOIN games g ON g.id = a.game_id '
      'WHERE o.user_id = ? ORDER BY o.tanggal_order DESC, o.id DESC',
      [uid],
    );
    final windowStart = toDb(DateTime.now().subtract(const Duration(days: complaintWindowDays)));
    return rows.map((r) {
      final m = Map<String, Object?>.from(r);
      final status = m['status_order'];
      if (status == 'lunas' || status == 'selesai') {
        m['kredensial'] = decryptCredentials(m['kredensial_enc'] as String);
        final v = m['verified_at'] as String?;
        m['bisa_komplain'] = v != null && v.compareTo(windowStart) >= 0;
      } else {
        m['kredensial'] = null;
        m['bisa_komplain'] = false;
      }
      m.remove('kredensial_enc');
      return m;
    }).toList();
  }

  Future<void> confirmDone(int orderId) async {
    final uid = _need(['customer']);
    final n = await db.rawUpdate(
      "UPDATE orders SET status_order = 'selesai' WHERE id = ? AND user_id = ? AND status_order = 'lunas'",
      [orderId, uid],
    );
    if (n == 0) throw AppException('Pesanan tidak dapat dikonfirmasi.');
  }

  Future<void> cancelOrder(int orderId) async {
    final uid = _need(['customer']);
    await db.transaction<void>((txn) async {
      final rows = await txn.rawQuery(
        "SELECT o.id, o.account_id FROM orders o WHERE o.id = ? AND o.user_id = ? AND o.status_order = 'pending' "
        "AND NOT EXISTS (SELECT 1 FROM payments p WHERE p.order_id = o.id AND p.status_bayar = 'menunggu_verifikasi')",
        [orderId, uid],
      );
      if (rows.isEmpty) throw AppException('Order tidak dapat dibatalkan.');
      await txn.rawUpdate("UPDATE orders SET status_order = 'batal' WHERE id = ?", [orderId]);
      await txn.rawUpdate(
        "UPDATE game_accounts SET status = 'tersedia' WHERE id = ? AND status = 'dipesan'",
        [rows.first['account_id']],
      );
    });
  }

  Future<List<Row>> eligibleOrders() async {
    final uid = _need(['customer']);
    return db.rawQuery(
      "SELECT o.id, o.kode_order, a.kode_akun, a.judul_listing FROM orders o "
      "JOIN game_accounts a ON a.id = o.account_id "
      "WHERE o.user_id = ? AND o.status_order IN ('lunas','selesai') "
      "AND EXISTS (SELECT 1 FROM payments p WHERE p.order_id = o.id AND p.status_bayar = 'lunas' AND p.verified_at >= ?) "
      "ORDER BY o.tanggal_order DESC, o.id DESC",
      [uid, toDb(DateTime.now().subtract(const Duration(days: complaintWindowDays)))],
    );
  }

  Future<void> createComplaint({required int orderId, required String judul, required String deskripsi}) async {
    final uid = _need(['customer']);
    final allowed = (await eligibleOrders()).map((r) => asInt(r['id'])).toList();
    final errors = <String>[];
    if (!allowed.contains(orderId)) {
      errors.add(
        'Komplain hanya dapat diajukan pada order lunas atau selesai, paling lambat $complaintWindowDays hari sejak pembayaran diverifikasi.',
      );
    }
    final j = judul.trim();
    final d = deskripsi.trim();
    if (j.isEmpty || j.length > 150) errors.add('Judul komplain wajib diisi (maksimal 150 karakter).');
    if (d.length < 10) errors.add('Deskripsi komplain minimal 10 karakter.');
    if (errors.isNotEmpty) throw AppException(errors.join('\n'));
    await db.insert('complaints', {
      'user_id': uid,
      'order_id': orderId,
      'judul_keluhan': j,
      'deskripsi': d,
      'status_keluhan': 'menunggu',
      'created_at': toDb(DateTime.now()),
    });
  }

  Future<List<Row>> myComplaints() async {
    final uid = _need(['customer']);
    return db.rawQuery(
      'SELECT c.id, c.judul_keluhan, c.deskripsi, c.status_keluhan, c.tanggapan, c.created_at, '
      'o.kode_order, a.kode_akun, s.nama_lengkap AS ditangani_oleh '
      'FROM complaints c JOIN orders o ON o.id = c.order_id JOIN game_accounts a ON a.id = o.account_id '
      'LEFT JOIN users s ON s.id = c.handled_by WHERE c.user_id = ? ORDER BY c.created_at DESC, c.id DESC',
      [uid],
    );
  }

  Future<Map<String, int>> stock() async {
    final rows = await db.rawQuery('SELECT status, COUNT(*) AS jumlah FROM game_accounts GROUP BY status');
    return {for (final r in rows) r['status'] as String: asInt(r['jumlah'])};
  }

  Future<List<Row>> queue({int? limit}) async {
    _need(['staff']);
    await expireOrders();
    return db.rawQuery(
      "SELECT p.id, p.tanggal_bayar, p.metode, p.nominal, p.bukti_transfer, o.kode_order, u.nama_lengkap, "
      "a.kode_akun, a.judul_listing "
      "FROM payments p JOIN orders o ON o.id = p.order_id JOIN users u ON u.id = o.user_id "
      "JOIN game_accounts a ON a.id = o.account_id "
      "WHERE p.status_bayar = 'menunggu_verifikasi' ORDER BY p.tanggal_bayar ASC LIMIT ?",
      [limit ?? -1],
    );
  }

  Future<List<Row>> recentPaid() async {
    _need(['staff']);
    return db.rawQuery(
      "SELECT p.id, p.verified_at, p.nominal, o.kode_order, u.nama_lengkap "
      "FROM payments p JOIN orders o ON o.id = p.order_id JOIN users u ON u.id = o.user_id "
      "WHERE p.status_bayar = 'lunas' ORDER BY p.verified_at DESC LIMIT 10",
    );
  }

  Future<Row> staffDashboard() async {
    _need(['staff']);
    await expireOrders();
    return {
      'menunggu': await _count("SELECT COUNT(*) FROM payments WHERE status_bayar = 'menunggu_verifikasi'"),
      'keluhan': await _count("SELECT COUNT(*) FROM complaints WHERE status_keluhan <> 'selesai'"),
      'stock': await stock(),
      'queue': await queue(limit: 5),
    };
  }

  Future<void> approvePayment(int paymentId) async {
    final staffId = _need(['staff']);
    await db.transaction<void>((txn) async {
      final pay = await txn.rawQuery('SELECT id, order_id, status_bayar FROM payments WHERE id = ?', [paymentId]);
      if (pay.isEmpty || pay.first['status_bayar'] != 'menunggu_verifikasi') {
        throw AppException('Pembayaran tidak ditemukan atau sudah diproses.');
      }
      final ord = await txn.rawQuery('SELECT id, account_id, status_order FROM orders WHERE id = ?', [pay.first['order_id']]);
      if (ord.isEmpty || ord.first['status_order'] != 'pending') {
        throw AppException('Order sudah tidak berstatus pending, pembayaran tidak dapat disetujui.');
      }
      await txn.rawUpdate(
        "UPDATE payments SET status_bayar = 'lunas', verified_by = ?, verified_at = ?, catatan_verifikasi = 'Bukti sesuai' "
        "WHERE id = ? AND status_bayar = 'menunggu_verifikasi'",
        [staffId, toDb(DateTime.now()), paymentId],
      );
      await txn.rawUpdate("UPDATE orders SET status_order = 'lunas' WHERE id = ?", [ord.first['id']]);
      await txn.rawUpdate("UPDATE game_accounts SET status = 'terjual' WHERE id = ?", [ord.first['account_id']]);
    });
  }

  Future<void> rejectPayment(int paymentId, String note) async {
    final staffId = _need(['staff']);
    final n = note.trim();
    if (n.isEmpty) throw AppException('Catatan penolakan wajib diisi.');
    final changed = await db.rawUpdate(
      "UPDATE payments SET status_bayar = 'ditolak', catatan_verifikasi = ?, verified_by = ?, verified_at = ? "
      "WHERE id = ? AND status_bayar = 'menunggu_verifikasi'",
      [n, staffId, toDb(DateTime.now()), paymentId],
    );
    if (changed == 0) throw AppException('Pembayaran tidak ditemukan atau sudah diproses.');
  }

  Future<List<Row>> manualOrders() async {
    _need(['staff']);
    await expireOrders();
    return db.rawQuery(
      "SELECT o.id, o.kode_order, o.harga_saat_beli, o.batas_bayar, u.nama_lengkap, a.kode_akun, a.judul_listing "
      "FROM orders o JOIN users u ON u.id = o.user_id JOIN game_accounts a ON a.id = o.account_id "
      "WHERE o.status_order = 'pending' "
      "AND NOT EXISTS (SELECT 1 FROM payments p WHERE p.order_id = o.id AND p.status_bayar = 'menunggu_verifikasi') "
      "ORDER BY o.batas_bayar ASC",
    );
  }

  Future<int> manualPayment({required int orderId, required String metode, required double nominal}) async {
    final staffId = _need(['staff']);
    return db.transaction<int>((txn) async {
      final rows = await txn.rawQuery(
        'SELECT id, account_id, harga_saat_beli, status_order FROM orders WHERE id = ?',
        [orderId],
      );
      if (rows.isEmpty || rows.first['status_order'] != 'pending') {
        throw AppException('Order tidak ditemukan atau tidak berstatus pending.');
      }
      final order = rows.first;
      final waiting = Sqflite.firstIntValue(await txn.rawQuery(
            "SELECT COUNT(*) FROM payments WHERE order_id = ? AND status_bayar = 'menunggu_verifikasi'",
            [orderId],
          )) ??
          0;
      if (waiting > 0) {
        throw AppException('Order ini memiliki bukti yang menunggu verifikasi. Proses melalui halaman verifikasi.');
      }
      if (!paymentMethods.contains(metode)) throw AppException('Metode pembayaran tidak valid.');
      if ((nominal - asDouble(order['harga_saat_beli'])).abs() > 0.001) {
        throw AppException('Nominal harus sama dengan total order (${rupiah(asDouble(order['harga_saat_beli']))}).');
      }
      final now = toDb(DateTime.now());
      final paymentId = await txn.insert('payments', {
        'order_id': orderId,
        'tanggal_bayar': now,
        'metode': metode,
        'nominal': order['harga_saat_beli'],
        'bukti_transfer': null,
        'status_bayar': 'lunas',
        'catatan_verifikasi': 'Pembayaran manual dicatat staff',
        'verified_by': staffId,
        'verified_at': now,
      });
      await txn.rawUpdate("UPDATE orders SET status_order = 'lunas' WHERE id = ?", [orderId]);
      await txn.rawUpdate("UPDATE game_accounts SET status = 'terjual' WHERE id = ?", [order['account_id']]);
      return paymentId;
    });
  }

  Future<Row?> receipt(int paymentId) async {
    _need(['staff']);
    final rows = await db.rawQuery(
      "SELECT p.id, p.tanggal_bayar, p.metode, p.nominal, p.verified_at, o.kode_order, "
      "u.nama_lengkap AS pembeli, u.no_hp, a.kode_akun, a.judul_listing, g.nama_game, s.nama_lengkap AS petugas "
      "FROM payments p JOIN orders o ON o.id = p.order_id JOIN users u ON u.id = o.user_id "
      "JOIN game_accounts a ON a.id = o.account_id JOIN games g ON g.id = a.game_id "
      "LEFT JOIN users s ON s.id = p.verified_by WHERE p.id = ? AND p.status_bayar = 'lunas'",
      [paymentId],
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<Row>> accountsForStatus() async {
    _need(['staff']);
    await expireOrders();
    return db.rawQuery(
      'SELECT a.id, a.kode_akun, a.judul_listing, a.status, g.nama_game '
      'FROM game_accounts a JOIN games g ON g.id = a.game_id ORDER BY a.kode_akun',
    );
  }

  Future<String> toggleAccountStatus(int id, String target) async {
    _need(['staff']);
    const map = {'ditangguhkan': 'tersedia', 'tersedia': 'ditangguhkan'};
    final current = map[target];
    if (current == null) throw AppException('Status tujuan tidak valid.');
    final n = await db.rawUpdate('UPDATE game_accounts SET status = ? WHERE id = ? AND status = ?', [target, id, current]);
    if (n == 0) throw AppException('Akun yang dipesan atau terjual tidak dapat diubah statusnya.');
    return 'Status akun diperbarui menjadi $target.';
  }

  Future<List<Row>> allComplaints() async {
    _need(['staff']);
    return db.rawQuery(
      "SELECT c.id, c.judul_keluhan, c.deskripsi, c.status_keluhan, c.tanggapan, c.created_at, "
      "u.nama_lengkap AS pelapor, u.no_hp, o.kode_order, a.kode_akun, s.nama_lengkap AS ditangani_oleh "
      "FROM complaints c JOIN users u ON u.id = c.user_id JOIN orders o ON o.id = c.order_id "
      "JOIN game_accounts a ON a.id = o.account_id LEFT JOIN users s ON s.id = c.handled_by "
      "ORDER BY (c.status_keluhan = 'selesai') ASC, c.created_at ASC, c.id ASC",
    );
  }

  Future<void> updateComplaint({required int id, required String status, required String tanggapan}) async {
    final staffId = _need(['staff']);
    if (status != 'diproses' && status != 'selesai') throw AppException('Status tidak valid.');
    final t = tanggapan.trim();
    if (t.isEmpty) throw AppException('Tanggapan wajib diisi.');
    final n = await db.rawUpdate(
      "UPDATE complaints SET status_keluhan = ?, tanggapan = ?, handled_by = ? WHERE id = ? AND status_keluhan <> 'selesai'",
      [status, t, staffId, id],
    );
    if (n == 0) throw AppException('Komplain tidak ditemukan atau sudah selesai.');
  }

  Future<Row> ownerDashboard() async {
    _need(['owner']);
    await expireOrders();
    final st = await stock();
    final paid = "p.status_bayar = 'lunas' AND o.status_order IN ('lunas','selesai')";
    final total = await db.rawQuery(
      'SELECT COALESCE(SUM(p.nominal), 0) AS t FROM payments p JOIN orders o ON o.id = p.order_id WHERE $paid',
    );
    final month = await db.rawQuery(
      "SELECT COALESCE(SUM(p.nominal), 0) AS t FROM payments p JOIN orders o ON o.id = p.order_id "
      "WHERE $paid AND substr(p.verified_at, 1, 7) = ?",
      [currentMonthKey()],
    );
    final unpaid = await db.rawQuery(
      "SELECT COUNT(*) AS jumlah, COALESCE(SUM(harga_saat_beli), 0) AS nilai FROM orders WHERE status_order = 'pending'",
    );
    final monthly = await db.rawQuery(
      "SELECT substr(p.verified_at, 1, 7) AS bulan, COUNT(*) AS jumlah_transaksi, SUM(p.nominal) AS total_pendapatan "
      "FROM payments p JOIN orders o ON o.id = p.order_id WHERE $paid "
      "GROUP BY substr(p.verified_at, 1, 7) ORDER BY bulan DESC LIMIT 6",
    );
    return {
      'stock': st,
      'totalAccounts': st.values.fold<int>(0, (a, b) => a + b),
      'revenueTotal': asDouble(total.first['t']),
      'revenueMonth': asDouble(month.first['t']),
      'unpaidCount': asInt(unpaid.first['jumlah']),
      'unpaidValue': asDouble(unpaid.first['nilai']),
      'monthly': monthly,
    };
  }

  Future<List<Row>> gamesWithCount() async {
    _need(['owner']);
    return db.rawQuery(
      'SELECT g.id, g.nama_game, g.genre, g.platform, COUNT(a.id) AS jumlah_akun '
      'FROM games g LEFT JOIN game_accounts a ON a.game_id = g.id '
      'GROUP BY g.id, g.nama_game, g.genre, g.platform ORDER BY g.nama_game',
    );
  }

  Future<void> saveGame({int id = 0, required String nama, required String genre, required String platform}) async {
    _need(['owner']);
    final n = nama.trim();
    final g = genre.trim();
    final pl = platform.trim();
    if (n.isEmpty || n.length > 100 || pl.isEmpty || pl.length > 50 || g.length > 50) {
      throw AppException('Nama game dan platform wajib diisi (nama maks. 100, genre dan platform maks. 50 karakter).');
    }
    try {
      if (id > 0) {
        await db.update(
          'games',
          {'nama_game': n, 'genre': g.isEmpty ? null : g, 'platform': pl},
          where: 'id = ?',
          whereArgs: [id],
        );
      } else {
        await db.insert('games', {
          'nama_game': n,
          'genre': g.isEmpty ? null : g,
          'platform': pl,
          'created_at': toDb(DateTime.now()),
        });
      }
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError() || _isForeignKeyError(e)) {
        throw AppException('Operasi ditolak: nama game sudah ada atau data masih dipakai.');
      }
      throw AppException('Terjadi kesalahan basis data.');
    }
  }

  Future<void> deleteGame(int id) async {
    _need(['owner']);
    final cnt = await _count('SELECT COUNT(*) FROM game_accounts WHERE game_id = ?', [id]);
    if (cnt > 0) throw AppException('Game tidak dapat dihapus karena sudah memiliki akun.');
    await db.delete('games', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Row>> accountsForOwner() async {
    _need(['owner']);
    return db.rawQuery(
      'SELECT a.id, a.kode_akun, a.judul_listing, a.harga, a.status, a.foto, g.nama_game '
      'FROM game_accounts a JOIN games g ON g.id = a.game_id ORDER BY a.kode_akun',
    );
  }

  Future<Row?> accountForEdit(int id) async {
    _need(['owner']);
    final rows = await db.rawQuery(
      'SELECT id, game_id, judul_listing, level_rank, deskripsi, harga, foto FROM game_accounts WHERE id = ?',
      [id],
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<String> saveAccount({
    int id = 0,
    required int gameId,
    required String judul,
    required String rank,
    required String deskripsi,
    required String hargaRaw,
    XFile? foto,
    required String credUser,
    required String credPass,
  }) async {
    _need(['owner']);
    final errors = <String>[];
    final j = judul.trim();
    final r = rank.trim();
    final d = deskripsi.trim();
    final harga = parseNominal(hargaRaw);
    final cu = credUser.trim();
    final cp = credPass.trim();
    if (await _count('SELECT COUNT(*) FROM games WHERE id = ?', [gameId]) == 0) errors.add('Game wajib dipilih.');
    if (j.isEmpty || j.length > 150) errors.add('Judul listing wajib diisi (maksimal 150 karakter).');
    if (r.length > 60) errors.add('Level atau rank maksimal 60 karakter.');
    if (harga <= 0) errors.add('Harga harus lebih dari 0.');
    if (id == 0 && (cu.isEmpty || cp.isEmpty)) errors.add('Username dan password akun game wajib diisi untuk akun baru.');
    if (cu.isEmpty != cp.isEmpty) errors.add('Isi username dan password akun game sekaligus, atau kosongkan keduanya.');
    String? newPhoto;
    if (errors.isEmpty && foto != null) {
      try {
        newPhoto = await saveImage(foto, 'akun');
      } on AppException catch (e) {
        errors.add(e.message);
      }
    }
    if (errors.isNotEmpty) throw AppException(errors.join('\n'));

    if (id > 0) {
      final old = await db.rawQuery('SELECT foto FROM game_accounts WHERE id = ?', [id]);
      final values = <String, Object?>{
        'game_id': gameId,
        'judul_listing': j,
        'level_rank': r.isEmpty ? null : r,
        'deskripsi': d,
        'harga': harga,
      };
      if (newPhoto != null) values['foto'] = newPhoto;
      if (cu.isNotEmpty && cp.isNotEmpty) values['kredensial_enc'] = encryptCredentials(cu, cp);
      await db.update('game_accounts', values, where: 'id = ?', whereArgs: [id]);
      if (newPhoto != null && old.isNotEmpty) deleteUpload('akun', old.first['foto']);
      return 'Akun game diperbarui.';
    }
    final kode = await _nextCode(db, 'game_accounts', 'kode_akun', 'YGGA-');
    await db.insert('game_accounts', {
      'kode_akun': kode,
      'game_id': gameId,
      'judul_listing': j,
      'level_rank': r.isEmpty ? null : r,
      'deskripsi': d,
      'harga': harga,
      'foto': newPhoto,
      'kredensial_enc': encryptCredentials(cu, cp),
      'status': 'tersedia',
      'created_at': toDb(DateTime.now()),
    });
    return 'Akun game $kode ditambahkan.';
  }

  Future<void> deleteAccount(int id) async {
    _need(['owner']);
    final cnt = await _count('SELECT COUNT(*) FROM orders WHERE account_id = ?', [id]);
    if (cnt > 0) throw AppException('Akun tidak dapat dihapus karena sudah dipakai transaksi.');
    final f = await db.rawQuery('SELECT foto FROM game_accounts WHERE id = ?', [id]);
    await db.delete('game_accounts', where: 'id = ?', whereArgs: [id]);
    if (f.isNotEmpty) deleteUpload('akun', f.first['foto']);
  }

  Future<List<Row>> allUsers() async {
    _need(['owner']);
    return db.rawQuery(
      "SELECT id, nama_lengkap, email, no_hp, role, status_akun, created_at FROM users "
      "ORDER BY CASE role WHEN 'owner' THEN 0 WHEN 'staff' THEN 1 ELSE 2 END, nama_lengkap",
    );
  }

  Future<void> saveStaff({int id = 0, required String nama, required String email, required String hp, required String pass}) async {
    _need(['owner']);
    final errors = <String>[];
    final n = nama.trim();
    final e = email.trim();
    final h = hp.trim();
    if (n.isEmpty || n.length > 100) errors.add('Nama lengkap wajib diisi (maksimal 100 karakter).');
    if (!_emailRe.hasMatch(e) || e.length > 100) errors.add('Format email tidak valid.');
    if (!_phoneRe.hasMatch(h)) errors.add('Nomor HP tidak valid.');
    if (id == 0 && pass.length < 8) errors.add('Password staff baru minimal 8 karakter.');
    if (id > 0 && pass.isNotEmpty && pass.length < 8) errors.add('Password baru minimal 8 karakter.');
    if (errors.isEmpty) {
      final dup = await db.rawQuery('SELECT id FROM users WHERE email = ? AND id <> ?', [e, id]);
      if (dup.isNotEmpty) errors.add('Email sudah digunakan.');
    }
    if (errors.isEmpty && id > 0) {
      final role = await db.rawQuery('SELECT role FROM users WHERE id = ?', [id]);
      if (role.isEmpty || role.first['role'] != 'staff') errors.add('Hanya akun staff yang dapat diubah dari form ini.');
    }
    if (errors.isNotEmpty) throw AppException(errors.join('\n'));
    if (id > 0) {
      final values = <String, Object?>{'nama_lengkap': n, 'email': e, 'no_hp': h};
      if (pass.isNotEmpty) values['password'] = hashPassword(pass);
      await db.update('users', values, where: "id = ? AND role = 'staff'", whereArgs: [id]);
    } else {
      await db.insert('users', {
        'nama_lengkap': n,
        'email': e,
        'no_hp': h,
        'password': hashPassword(pass),
        'role': 'staff',
        'status_akun': 'aktif',
        'created_at': toDb(DateTime.now()),
      });
    }
  }

  Future<void> setUserStatus(int id, String target) async {
    _need(['owner']);
    if (target != 'aktif' && target != 'nonaktif') throw AppException('Status tidak valid.');
    final n = await db.rawUpdate("UPDATE users SET status_akun = ? WHERE id = ? AND role <> 'owner'", [target, id]);
    if (n == 0) throw AppException('Akun owner tidak dapat dinonaktifkan.');
  }

  Future<void> deleteStaff(int id) async {
    _need(['owner']);
    try {
      final n = await db.delete('users', where: "id = ? AND role = 'staff'", whereArgs: [id]);
      if (n == 0) throw AppException('Hanya akun staff yang dapat dihapus.');
    } on DatabaseException catch (e) {
      if (_isForeignKeyError(e)) {
        throw AppException('Staff ini memiliki riwayat transaksi. Nonaktifkan akun, jangan dihapus.');
      }
      rethrow;
    }
  }

  Future<Row> report(String month) async {
    _need(['owner']);
    await expireOrders();
    final paid = "p.status_bayar = 'lunas' AND o.status_order IN ('lunas','selesai')";
    final recap = await db.rawQuery(
      "SELECT substr(p.verified_at, 1, 7) AS bulan, COUNT(*) AS jumlah_transaksi, SUM(p.nominal) AS total_pendapatan "
      "FROM payments p JOIN orders o ON o.id = p.order_id WHERE $paid "
      "GROUP BY substr(p.verified_at, 1, 7) ORDER BY bulan DESC",
    );
    final sum = await db.rawQuery(
      "SELECT COUNT(*) AS jumlah, COALESCE(SUM(p.nominal), 0) AS total FROM payments p "
      "JOIN orders o ON o.id = p.order_id WHERE $paid AND substr(p.verified_at, 1, 7) = ?",
      [month],
    );
    final detail = await db.rawQuery(
      "SELECT p.verified_at, p.nominal, p.metode, o.kode_order, u.nama_lengkap, a.kode_akun, g.nama_game, "
      "s.nama_lengkap AS petugas FROM payments p JOIN orders o ON o.id = p.order_id "
      "JOIN users u ON u.id = o.user_id JOIN game_accounts a ON a.id = o.account_id "
      "JOIN games g ON g.id = a.game_id LEFT JOIN users s ON s.id = p.verified_by "
      "WHERE $paid AND substr(p.verified_at, 1, 7) = ? ORDER BY p.verified_at DESC",
      [month],
    );
    final unpaid = await db.rawQuery(
      "SELECT o.kode_order, o.harga_saat_beli, o.batas_bayar, u.nama_lengkap, a.kode_akun "
      "FROM orders o JOIN users u ON u.id = o.user_id JOIN game_accounts a ON a.id = o.account_id "
      "WHERE o.status_order = 'pending' ORDER BY o.batas_bayar ASC",
    );
    return {
      'recap': recap,
      'jumlah': asInt(sum.first['jumlah']),
      'total': asDouble(sum.first['total']),
      'detail': detail,
      'stock': await stock(),
      'unpaid': unpaid,
    };
  }
}

final Repo repo = Repo();
