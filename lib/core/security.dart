/*
Commentary for this file

Security helpers mapped from Table 4.1 of the laporan:
- hashPassword / verifyPassword: PBKDF2-HMAC-SHA256 with a random salt, replacing password_hash() / password_verify().
- encryptCredentials / decryptCredentials: AES-256-GCM, same layout as the PHP version (12 byte IV, then ciphertext
  with the 16 byte tag appended), replacing openssl_encrypt().
- validateImage: extension whitelist (jpg, jpeg, png, webp), maximum 2 MB, and a magic-byte check of the real file
  content, replacing finfo and getimagesize(). Messages match the PHP version.
- randomHex: random file names for uploads.
*/

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:path/path.dart' as p;

import 'constants.dart';
import 'types.dart';

const int _pbkdf2Iterations = 10000;

Uint8List _randomBytes(int n) {
  final r = Random.secure();
  return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
}

String randomHex(int bytes) =>
    _randomBytes(bytes).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

List<int> _pbkdf2(String password, List<int> salt, int iterations) {
  final hmac = Hmac(sha256, utf8.encode(password));
  var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
  final out = List<int>.from(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var j = 0; j < out.length; j++) {
      out[j] ^= u[j];
    }
  }
  return out;
}

String hashPassword(String password) {
  final salt = _randomBytes(16);
  final hash = _pbkdf2(password, salt, _pbkdf2Iterations);
  return 'pbkdf2:$_pbkdf2Iterations:${base64.encode(salt)}:${base64.encode(hash)}';
}

bool verifyPassword(String password, String stored) {
  final parts = stored.split(':');
  if (parts.length != 4 || parts[0] != 'pbkdf2') return false;
  final iterations = int.tryParse(parts[1]);
  if (iterations == null) return false;
  final expected = base64.decode(parts[3]);
  final actual = _pbkdf2(password, base64.decode(parts[2]), iterations);
  if (expected.length != actual.length) return false;
  var diff = 0;
  for (var i = 0; i < expected.length; i++) {
    diff |= expected[i] ^ actual[i];
  }
  return diff == 0;
}

enc.Key _encryptionKey() => enc.Key(Uint8List.fromList(sha256.convert(utf8.encode(appSecret)).bytes));

enc.Encrypter _encrypter() => enc.Encrypter(enc.AES(_encryptionKey(), mode: enc.AESMode.gcm, padding: null));

String encryptCredentials(String username, String password) {
  final iv = enc.IV(_randomBytes(12));
  final plain = jsonEncode({'username': username, 'password': password});
  final encrypted = _encrypter().encrypt(plain, iv: iv);
  return base64.encode([...iv.bytes, ...encrypted.bytes]);
}

Map<String, String>? decryptCredentials(String stored) {
  try {
    final raw = base64.decode(stored);
    if (raw.length < 29) return null;
    final iv = enc.IV(Uint8List.fromList(raw.sublist(0, 12)));
    final cipher = enc.Encrypted(Uint8List.fromList(raw.sublist(12)));
    final plain = _encrypter().decrypt(cipher, iv: iv);
    final data = jsonDecode(plain) as Map<String, dynamic>;
    return {'username': data['username'].toString(), 'password': data['password'].toString()};
  } catch (_) {
    return null;
  }
}

bool _hasMagic(List<int> h, String ext) {
  if (ext == 'jpg' || ext == 'jpeg') {
    return h.length >= 3 && h[0] == 0xFF && h[1] == 0xD8 && h[2] == 0xFF;
  }
  if (ext == 'png') {
    return h.length >= 8 && h[0] == 0x89 && h[1] == 0x50 && h[2] == 0x4E && h[3] == 0x47;
  }
  if (ext == 'webp') {
    return h.length >= 12 &&
        String.fromCharCodes(h.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(h.sublist(8, 12)) == 'WEBP';
  }
  return false;
}

Future<String> validateImage(String name, String path) async {
  const allowed = ['jpg', 'jpeg', 'png', 'webp'];
  var ext = p.extension(name).replaceFirst('.', '').toLowerCase();
  if (!allowed.contains(ext)) {
    ext = p.extension(path).replaceFirst('.', '').toLowerCase();
  }
  if (!allowed.contains(ext)) {
    throw AppException('Tipe berkas tidak diizinkan. Gunakan JPG, PNG, atau WEBP.');
  }
  final file = File(path);
  if (!await file.exists()) {
    throw AppException('Berkas belum dipilih.');
  }
  if (await file.length() > maxUploadBytes) {
    throw AppException('Ukuran berkas melebihi batas maksimum 2 MB.');
  }
  final raf = await file.open();
  final head = await raf.read(12);
  await raf.close();
  if (!_hasMagic(head, ext)) {
    throw AppException('Tipe berkas tidak diizinkan. Isi berkas tidak sesuai dengan ekstensinya.');
  }
  return ext == 'jpeg' ? 'jpg' : ext;
}
