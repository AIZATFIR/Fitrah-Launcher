# Focus Clock Ecosystem

Tiga app untuk satu alur: ingat tujuan, susun hari, lalu lihat kebiasaan yang benar-benar kamu jalani.

## Peran tiap app

- **Fitrah Launcher** menampilkan tujuan pilihanmu di Home Android. Tujuan boleh kosong; tidak ada contoh tujuan yang diisikan otomatis. Drawer aplikasi, izin screen time, dan overlay bersifat opsional.
- **Focus Clock** membantu menyusun kegiatan berdasarkan waktu, melihat kegiatan sekarang dan berikutnya, lalu memulai timer.
- **Sadar** mencatat kebiasaan, waktu fokus, dan refleksi. Panel kecil mengambang dapat dinyalakan bila dibutuhkan dan didukung platform.

## Alur harian

1. Tulis tujuan di Home jika ingin.
2. Buka Focus Clock. Susun kegiatan dengan mengetuk jalur waktu untuk satu jam atau menggeser rentang, lalu beri nama.
3. Lihat kegiatan terdekat di tab **Hari** dan mulai timer saat siap.
4. Gunakan Sadar untuk mencatat kebiasaan dan menutup hari dengan refleksi.

Hari tanpa jadwal berarti belum ada kegiatan yang disusun. App tidak menafsirkannya sebagai waktu luang dan tidak memilih tujuan untukmu.

## Data dan AI

Data disimpan lokal. Login dan sinkronisasi Firebase opsional dan mengikuti persetujuan per jenis data. Pendamping AI memakai provider dan API key pilihanmu; percakapan tidak disimpan setelah sesi berakhir. Izin screen time dan overlay Fitrah mati secara default.

## Menjalankan dari source

Repositori ini memakai Flutter. Fitur launcher Home dan screen time memerlukan Android; web dan desktop tidak memiliki akses Android tersebut.

```sh
flutter pub get
flutter run
```

Paket unduhan ekosistem akan diperbarui bersama setelah checkpoint akhir siap.
