# Focus Clock ecosystem

**Panduan pemilik · diperbarui 13 Desember 2026**

Tujuan ekosistem ini satu: saat membuka HP, kamu ingat arahmu, melihat hari yang sedang dijalani, lalu mudah memilih tindakan berikutnya. Gunakan tiga app sesuai tugasnya; tidak perlu mengisi semua waktu atau menyalakan fitur opsional.

## Peran app

- **Fitrah Launcher — ingat arah.** Tujuan di Home opsional dan selalu kosong sampai kamu menulisnya. Launcher dan daftar aplikasi membantu kamu membuka app yang dibutuhkan.
- **Focus Clock — susun dan jalani waktu.** Pilih energi, bentuk blok waktu pada jalur lurus, lalu tambahkan kegiatan praktis di dalam blok. Lihat bentuk hari pada clock face; mulai timer dari kegiatan yang siap dikerjakan.
- **Sadar — perhatikan pengulangan.** Catat kebiasaan dan refleksi. Panel kecil bersifat opsional; di Android panel dapat menampilkan timer Focus Clock bila keduanya diaktifkan.

## Alur harian

1. Di Home Fitrah, tulis tujuan kalau memang ingin melihatnya. Kosongkan bila belum tahu.
2. Di Focus Clock, pilih salah satu energi lalu buat blok: geser jalur ke bawah pada HP atau ke samping pada layar lebar. Ketuk jalur membuat blok satu jam.
3. Buka blok itu, geser untuk memilih waktu kegiatan, lalu tulis apa yang dikerjakan. Tempat dan catatan opsional dan tetap kosong sampai kamu mengisinya.
4. Kembali ke Focus Clock, lihat kegiatan sekarang atau berikutnya, lalu mulai timer saat siap.
5. Di Sadar, catat kebiasaan yang kamu jalani. Tutup hari dengan refleksi bila membantu.

Hari kosong berarti belum ada rencana. App tidak menyebutnya waktu luang atau mengisi tujuan contoh. Istirahat juga boleh direncanakan sebagai energi tersendiri.

## Data dan batas platform

- Data lokal tetap menjadi dasar pemakaian. Login dan sinkronisasi Firebase bersifat opsional; aktifkan hanya untuk data yang ingin dibawa lintas perangkat.
- Tujuan bersama dan handoff timer punya jalur tersendiri. Source kini menyamakan format task Focus Clock ↔ Fitrah, tetap membaca catatan lama `plannedTask`, dan membawa waktu, blok induk, serta tempat. Alur Firebase nyata lintas app dan pemulihan konflik masih perlu dibuktikan sebelum disebut siap.
- Handoff timer ke panel Sadar berlaku pada Android ketika panel diaktifkan dan izin overlay diberikan. Picture-in-Picture web mengikuti dukungan browser dan tidak tampil di atas app lain secara universal.
- AI bukan syarat untuk menulis tujuan, menyusun waktu, memulai timer, atau mencatat kebiasaan. Percakapan tidak disimpan setelah sesi berakhir.

## Acuan kerja

Dokumen di folder ini menyimpan riwayat dan keputusan arsitektur awal. Beberapa di antaranya dibuat sebelum pemilik menetapkan tiga app terpisah dan alur sekarang; bila isinya bertentangan, panduan ini dan kebutuhan pemilik terbaru yang berlaku. Spesifikasi produk Focus Clock terbaru ada di `Focus Clock - Claude/docs/product/PRD-5-clarity-first-focus-clock.md`.

Rilis ekosistem dilakukan setelah alur yang disepakati selesai dan ditinjau bersama. Owner preview lama adalah bahan uji, bukan bukti bahwa versi berikutnya sudah siap.
