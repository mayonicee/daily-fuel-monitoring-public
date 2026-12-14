# Daily Fuel Monitoring — Instruksi Agen

Gambaran project: [README.md](README.md) · fungsional: [docs/FSD.md](docs/FSD.md) · teknis: [docs/TSD.md](docs/TSD.md) · serah terima: [docs/handover.md](docs/handover.md).

## Auto-sync dokumentasi FSD/TSD

- Setiap selesai mengubah kode yang berdampak ke perilaku atau teknis, update `docs/FSD.md` dan/atau `docs/TSD.md` **di turn yang sama** tanpa menunggu diminta.
- Update `docs/FSD.md` jika berubah: fitur, alur utama, validasi, aturan bisnis, role/hak akses, status implementasi, atau batasan.
- Update `docs/TSD.md` jika berubah: dependency, struktur folder, arsitektur, cara run/build/migrasi, env var, skema DB/model (termasuk struktur tab Google Sheet & Question Metabase), endpoint/job/CLI (termasuk trigger & menu Apps Script), atau integrasi eksternal.
- Lewati update jika perubahan hanya styling/CSS, typo copywriting, refactor internal tanpa ubah perilaku, atau test.
- Cek `git status`, `git diff`, dan file baru dulu; edit bagian terdampak saja, jangan tulis ulang dari nol.
- Jangan hapus `## Catatan Konteks & Keputusan` atau jawaban `PERLU KONFIRMASI` yang sudah diisi user.
- Hapus atau tandai usang fitur, endpoint, tabel, atau env var yang dibuang.
- Bila memperkenalkan platform/alat eksternal baru (atau cara baru memakai yang lama, mis. Question Metabase baru), tambahkan penjelasan "apa itu, cara membuat, cara mengecek, error umum" di `docs/TSD.md` §11 (Panduan platform) dan istilah bisnis baru di `docs/FSD.md` §5 (Glosarium).
- Bila SQL Question Metabase diubah/ditambah, perbarui backup-nya di `docs/metabase-sql/<id>_<kunci>.sql` (SQL + ID template tag) di turn yang sama.
- Sertakan path file sumber untuk item baru dan jangan salin secret (API key, token, password, isi `.env`/`mb_api_key.txt`, Script Properties); tulis nama variabel dan fungsinya saja.
- Jangan mengarang perilaku yang tidak terbukti di kode; hal di luar repo ditulis `PERLU KONFIRMASI: <pertanyaan singkat>`.
- Tutup respons dengan 1-3 baris ringkasan perubahan `FSD.md`/`TSD.md`, atau alasan singkat jika dilewati.
