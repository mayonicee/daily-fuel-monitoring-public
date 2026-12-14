# Serah terima repo ke akun GitHub akbarfadhilla
Status: BERJALAN · Service: seluruh project (monorepo) · Diperbarui: 2026-12-11 16:20

## Sedang dikerjakan
Project dirapikan jadi 1 repo gabungan untuk di-push ke github.com/akbarfadhilla.

## Status terakhir
- Struktur baru sudah di-commit & push (de9f49d): apps/fr-dashboard, apps-script/sheet-autofill,
  apps-script/fr-webapp-legacy, docs/handover.md, README root, .gitignore root.
- `.git` root = riwayat eks `mayonicee/fuel-monitoring-fr` (remote di-rename `legacy-mayonicee-fr`).
- Dihapus: perunit-dashboard/ (salinan tanpa git dari mayonicee/fuel-monitoring), file .pem.
- Uji lokal serve.py: /, /assets/berau-logo.png, /fuel.html?embed=1 = 200.
- Scan secret riwayat git + Apps Script: bersih.

## Keputusan penting
- 1 repo gabungan; riwayat fr-dashboard dibawa. Vercel dipindah ke repo baru (Root Directory apps/fr-dashboard).

## Langkah berikutnya
1. ✅ 2026-12-03 commit de9f49d, push ke github.com/akbarfadhilla/daily-fuel-monitoring (PRIVAT, 13 commit).
   gh aktif = akbarfadhilla (mayonicee masih tersimpan: `gh auth switch -u mayonicee`).
2. ✅ 2026-12-07 Vercel akbarfadhilla (project daily-fuel-monitoring) aktif; domain fuel-monitoring-ten.vercel.app
   dipindah ke sana (curl: / 200, /api/sheet ok:true; daily-fuel-monitoring.vercel.app 307 → domain ini).
3. ✅ 2026-12-11 user konfirmasi MB_API_KEY sudah terisi di Vercel akbarfadhilla. Dokumentasi FSD/TSD dibuat (docs/FSD.md, docs/TSD.md).
4. ✅ 2026-12-11 commit lokal (pesan "Add FSD/TSD handover docs, Metabase SQL backups; drop legacy Web App and demo mode"):
   hapus Web App lama + DEMO_MODE, serve.py teruskan /api/sheet, FSD/TSD/CLAUDE.md/AGENTS.md, docs/metabase-sql/ #40–#49.
   Uji lokal Chrome headless (CDP): fuel.html 9 Question = 200, 0 error JS, hasil identik dgn prod
   (6 spinner & 27 baris Kelengkapan juga di prod); Monthly & Daily tampil, /api/sheet 200.
5. **BELUM PUSH**: `git push` gagal "Repository not found" karena gh aktif = mayonicee. User:
   `gh auth switch -u akbarfadhilla` lalu `git push origin main`. Sesudah deploy Vercel: cek prod
   /api/sheet ok:true + Monthly/Daily/Per Unit tampil.
6. User (akun Google lama): Archive deployment Web App lama `1KaWIEEG…` (@14 AKfycbx2…) SETELAH langkah 5 lolos
   dan dipastikan notebook 05_Fuel_Ratio_Sync_OPTA_Metabase.ipynb tidak dipakai lagi; arsipkan sheet .xlsx lama.
7. Semua beres → hapus file ini.

## Jangan lakukan
- Jangan push ke `legacy-mayonicee-fr`: Vercel lama tanpa Root Directory → deploy patah.
- Jangan matikan fuel-monitoring-dashboard.vercel.app sebelum MB_API_KEY terisi di Vercel baru (fallback /mb).
