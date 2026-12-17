/*
Commentary for this file

Business constants taken from the laporan and from config/database.php of the PHP version:
- orderPaymentHours is the payment deadline (24 hours, section 2.2 step 3).
- complaintWindowDays is the complaint window after payment is verified (3 days, section 2.3).
- maxUploadBytes is the 2 MB upload limit (Table 4.1).
- appSecret derives the AES-256-GCM key used for game credentials. In the PHP version the key lives on the
  server. Here it ships inside the app, so treat it as obfuscation for a demo, not real secrecy. For production,
  move credentials behind a server API.
*/

const String appSecret = 'ganti-dengan-kunci-rahasia-yang-panjang-dan-acak-YGGA-2026';
const int orderPaymentHours = 24;
const int complaintWindowDays = 3;
const int maxUploadBytes = 2 * 1024 * 1024;
const List<String> paymentMethods = ['transfer_bank', 'qris', 'ewallet'];
const String transferInfo =
    'Transfer ke rekening BCA 123-456-7890 a.n. YGGA, atau QRIS / e-wallet 0812-0000-0001, lalu unggah buktinya di bawah.';
