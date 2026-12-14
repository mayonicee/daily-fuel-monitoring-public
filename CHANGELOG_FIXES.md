# CHANGELOG_FIXES — Daily Fuel Monitoring

Catatan perbaikan terverifikasi (terbaru → terlama).

<!-- ENTRI BARU DI BAWAH BARIS INI -->

### Fix #5 — Dashboard fuel-monitoring-ten masih menampilkan sheet .xlsx lama: baca sheet baru lewat export CSV publik (tanpa deploy Web App)

| | |
|---|---|
| Tanggal | 2026-12-01 |
| File | `fr-dashboard/api/sheet.js`, `fr-dashboard/index.html` (komentar) — repo mayonicee/fuel-monitoring-fr, commit 247fee5 |
| Masalah | https://fuel-monitoring-ten.vercel.app membaca `/api/sheet` → Web App lama `AKfycbx2gC0…?action=dashboard` → sheet .xlsx LAMA (1BtX3fHG…), bukan sheet baru yang diisi Fix #4. |
| Akar | Web App baru tak bisa dibuat: `clasp deploy` → "Only users in the same domain as the script owner may deploy this script" (script milik akun lain, bukan internbipc), dan dialog New deployment di editor → "Something went wrong". |
| Fix | Sheet baru dibagikan "siapa pun dengan link" → `api/sheet.js` mengambil `…/export?format=csv&gid=<tab>` (Monthly 1995685421, OB 1118271256, Coal 1357791538), parse CSV, konversi ke JSON format Web App lama: tanggal M/D/YYYY → yyyy-MM-dd, angka "  5,816,638 " → Number, akuntansi "(0.08)" → -0.08, "-" → 0; filter baris harian seperti dulu. Web App lama = cadangan (respons diberi `warning`). Cache CDN 60 dtk, `?fresh=1` no-store. **Jangan pakai `gviz/tq`** — tebakan tipe kolomnya mengosongkan sel (tanggal baris 2 jadi ""). |
| Verifikasi | Lokal vs output Web App lama (data sama): OB 7434/7434 & COAL 7434/7434 sel identik; Monthly 10143/10368, 225 sisanya hanya spasi teks (" Digabung ke C2HST ") yang di-trim frontend `s()`. Live ~10 dtk setelah push: `/api/sheet?fresh=1` → `source: google-sheet`, OB 799 / COAL 797 / Monthly 432 baris, 27–30 Nov ada volume & distance; halaman 200. |
| Pelajaran | Sheet yang sudah dibagikan via link bisa dibaca serverless lewat export CSV — tidak perlu Web App/deploy. Bandingkan per sel dengan output lama sebelum mengganti sumber data. |
| Log Keyword | fuel-monitoring-ten, api/sheet, export?format=csv, gviz, same domain deploy, Something went wrong, sheet-autofill-metabase |
| Deploy | ✅ LIVE 2026-12-01 (Vercel, commit 247fee5) |

### Fix #4 — Volume/distance OPTA tanpa VPN: autofill sheet langsung dari replika OPTA di Metabase (Apps Script terikat sheet)

| | |
|---|---|
| Tanggal | 2026-12-01 |
| File | `sheet-autofill/Code.js` (baru, clasp → Apps Script 17tNKZpY… terikat ke Google Sheet 1CFGx_JM…, "ver_02_…Master Plus Binsua") |
| Masalah | Lanjutan Fix #3: SSH jumphost 52.74.245.15:22 tetap ETIMEDOUT walau VPN Fortinet aktif (rute lewat VPN, ping OK, port tertutup) → volume/distance 27–30 Nov tak bisa diambil. |
| Akar | Jalur OPTA lama butuh SSH + MySQL dari laptop. Metabase (publik, AWS ELB) punya replika OPTA "OLAP OPTA" (db 15, Postgres, sinkron tiap jam) tapi hanya tabel mentah — view `view_actual_OB`/`coal_all`/`*_distance_new` tidak ada. Replika menyimpan riwayat edit: `detail_id` sama muncul >1× (SMO/MTN 4×) → harus ambil versi `updated_at` terakhir. |
| Fix | SQL lewat `/api/dataset` db 15: header & detail `distinct on … order by updated_at desc`, `type_id=1` (Aktual), parameter 1=Volume OB, 7=OB Distance, 3=Volume Coal Getting, 8=Coal Distance, site/kontraktor dari `opta_m_sites`/`opta_m_contractors`. Fuel tetap Question #49. Tulis hanya sel non-formula yang berubah (setValues per blok), hitung ulang ALL SITE, menu "Fuel Sync", trigger 07/12/17 WITA, rentang awal bulan s/d kemarin + 7 hari lookback. API key di Script Property `MB_API_KEY`. Distance > 25 km (OB) / 60 km (Coal) dilaporkan sebagai peringatan (input meter di OPTA), tetap ditulis apa adanya. |
| Verifikasi | Pemetaan vs sheet 1–26 Nov (isi dari view OPTA lama): **828/832 identik**; 4 beda = SMO distance 24 & 26 Nov yang dikoreksi di OPTA 27 Nov (sheet 0 → 2,973/3,022/16,806/19,086). Simulasi Node (mock Sheet, Metabase sungguhan) 1–30 Nov: OPTA 270 baris, fuel 515, **109 sel diisi** (vol/dist 27–30 Nov), 1149 sudah sama, 118 not_found (BMO1\|MTN OB/Coal, BMO1\|BUMA & MTL Coal). `clasp push` OK, pull = lokal. **PENDING verifikasi**: run pertama di Google (butuh otorisasi user) & trigger. |
| Pelajaran | Sebelum membangun ulang jalur data, cek apakah Metabase sudah punya replika sumbernya (`/api/database/<id>/metadata`). Replika inkremental bisa menyimpan banyak versi baris — selalu dedupe per primary key + `updated_at`. `is_anomaly` OPTA tak berguna (≈50% baris bertanda). |
| Log Keyword | sheet-autofill, OLAP OPTA, /api/dataset, distinct on, detail_id, MB_API_KEY, Fuel Sync, distance meter, sheet-autofill-metabase |
| Deploy | Kode ter-push ke Apps Script (HEAD). ✅ Sync manual oleh user 2026-12-01 terbukti: sheet baru berisi vol/dist 27–30 Nov & SMO dist 26 Nov = 3,022 (dulu 0). **PENDING**: jadwal otomatis (trigger) belum terverifikasi. `doGet` ada di kode tapi Web App tidak di-deploy (lihat Fix #5). |

### Fix #3 — Data OB/COAL 27–30 Nov kosong: OPTA tak terjangkau + rentang sync tak pernah mengulang akhir bulan lalu

| | |
|---|---|
| Tanggal | 2026-12-01 |
| File | `opta-metabase-sync/run_sync.cjs` (`resolveDateRange`, `CONFIG.opta`) |
| Masalah | Sheet OB & COAL: volume/distance kosong 27–30 Nov (FR/Status/Deviasi `#DIV/0!`); fuel 28–30 Nov sebagian (30 Nov hanya GMO/PAMA, BMO1/KDC kosong sejak 28 Nov, SMO 29 Nov 28 rb L vs normal ~100 rb L). |
| Akar | (1) Semua run Task Scheduler 19 Nov–1 Des: `OPTA gagal: Timed out while waiting for handshake`; `Test-NetConnection 52.74.245.15:22` = False → hanya fuel yang tertulis (volume 1–26 Nov berasal dari run manual di luar scheduler). (2) Metabase belum lengkap untuk hari-hari terakhir saat diambil, dan rentang `--auto` = awal bulan ini s/d kemarin → mulai tgl 2 bulan berikutnya, tanggal akhir bulan lalu TIDAK PERNAH di-sync ulang. (3) Kolom tanpa sumber (bukan bug sync): fuel LMO/MTN & BMO3/BAR (OB+Coal), BMO2/PAMA Coal, Coal LMO/BUMA 15–18 Nov; BMO1\|BUMA & BMO1\|MTL Coal tak punya baris di sheet. |
| Fix | `resolveDateRange`: rentang default = min(awal bulan [atau bulan lalu bila tgl 1], kemarin−6) s/d kemarin (`LOOKBACK_DAYS = 7`). Kredensial OPTA diganti sesuai user: host `10.11.58.136`, user `bc_read` (bisa override env `OPTA_DB_HOST`/`OPTA_DB_USER`/`OPTA_DB_PASSWORD`). |
| Verifikasi | Simulasi tanggal: 1 Des → 11-01..11-30; 2 Des → 11-25..12-01; 5 Des → 11-28..12-04; 8 Des → 12-01..12-07; 1 Jan → 12-01..12-31. Dry-run `--auto --no-opta` 1 Des → 2026-11-01..2026-11-30. **PENDING verifikasi**: koneksi OPTA dgn host/user baru (SSH masih ETIMEDOUT dari laptop) dan terisinya volume 27–30 Nov. |
| Pelajaran | Kredensial DB baru tak berguna bila SSH jumphost tak terjangkau — cek `Test-NetConnection 52.74.245.15 -Port 22` dulu. Sync harian harus selalu mengulang beberapa hari terakhir lintas bulan karena data sumber datang terlambat. |
| Log Keyword | handshake, ETIMEDOUT, LOOKBACK_DAYS, akhir bulan, bc_read, 10.11.58.136, #DIV/0! |
| Deploy | Kode lokal (dipakai Task Scheduler pada run berikutnya). Belum terverifikasi dengan OPTA. |

### Fix #2 — Sync harian OB/COAL tidak terjadwal: Task Scheduler "OPTA Metabase Sync Harian" tidak ada di laptop

| | |
|---|---|
| Tanggal | 2026-11-19 |
| File | `opta-metabase-sync/run_scheduled.bat` (baru) · Windows Task Scheduler |
| Masalah | Setelah ganti sheet ke "ver_02_…_Master Plus Binsua.xlsx" (id 1BtX3fHGTiAvGzKANS1WuYL9fXoVz1SDV), dicek apakah tab OB/COAL tetap terisi otomatis & terjadwal. `schtasks /query /tn "OPTA Metabase Sync Harian"` → task tidak ada; tidak ada satu pun file log sync. |
| Akar | `setup_task_scheduler.bat` tak pernah (lagi) dijalankan di laptop ini. Selain itu nama log di bat itu memakai `%DATE:~10,4%` yang salah untuk format tanggal lokal dd/mm/yyyy. |
| Fix | Task dibuat via `Register-ScheduledTask`: harian 07:30, 12:00, 17:00 WITA (diubah dari 07:00 atas permintaan user, hari yang sama), StartWhenAvailable (jalan susulan bila laptop mati jam 7), batas 1 jam. Aksi = `run_scheduled.bat` → `node run_sync.cjs --auto`, log ke `logs/sync_YYYY-MM-DD.log` (tanggal dari PowerShell). Web App/Apps Script TIDAK diubah — Script Property SPREADSHEET_ID sudah menunjuk sheet baru. |
| Verifikasi | Diagnostik Web App → spreadsheet baru, tab Monthly/OB/Coal. Run manual & run lewat Task Scheduler: "222 baris → 187 baris ditulis", LastTaskResult 0, NextRunTime 20/11/2026 07:00. Revisi Drive file baru 12:40 UTC (sesudah run) → tulisan ke .xlsx tersimpan. ALL SITE OB 18 Nov fuel = 207.394 L. 35 baris not_found = BMO1\|BUMA & BMO1\|MTL Coal (Binsua — hanya ada di tab Monthly, wajar). |
| Pelajaran | Jangan menganggap "terjadwal" hanya karena ada bat setup — cek `schtasks /query`. **OPTA SSH 52.74.245.15:22 tidak terjangkau dari jaringan laptop (Test-NetConnection gagal)** → saat itu yang ter-update hanya fuel (Metabase); volume & distance butuh jaringan/VPN yang bisa ke jumphost. Tab Monthly (termasuk Binsua) TIDAK diisi oleh sync ini. |
| Log Keyword | task scheduler, schtasks, OPTA Metabase Sync Harian, Master Plus Binsua, handshake timeout, OPTA gagal |
| Deploy | ✅ LIVE 2026-11-19 (task terdaftar di laptop LAPTOP-207U51HH) |

### Fix #1 — Sheet OB/Coal: volume & distance OPTA kosong (FR `#DIV/0!`) — akar: query collation, tanggal UTC, site "BMO 1", Apps Script cuma tulis fuel

| | |
|---|---|
| **Tanggal** | 2026-10-14 |
| **File** | `opta-metabase-sync/lib/opta.cjs`, `opta-metabase-sync/lib/combine.cjs` (2026-10-14 sore: `lib/` dilebur ke satu file `opta-metabase-sync/run_sync.cjs`, output dry-run identik 96/96 baris), `fr-dashboard/apps-script/Code.js` = `daily-dashboard/apps-script/Code.js` (Web App deployment `AKfycbx2gC0-…` @14) |
| **Masalah** | Untuk 9–13 Okt 2026, kolom "OB/Coal Actual" dan "Distance Actual" kosong → FR Actual, Status, Deviasi `#DIV/0!`. Hanya Fuel Usage Actual (Metabase) yang terisi. |
| **Akar** | (1) Jump host SSH tak terjangkau tanpa jaringan OPTA (TCP timeout port 22). (2) `actual_coal`: `Activity_Type = 'Coal Getting'` → `Illegal mix of collations (utf8mb4_general_ci) and (utf8mb4_unicode_ci)`. (3) mysql2 mengembalikan `Tanggal` sebagai Date UTC (`2026-10-12T16:00Z` = 13 Okt WITA); `String(Date).slice(0,10)` di combine → `"Tue Oct 13"`, kunci tak pernah cocok. (4) OPTA menulis site `"BMO 1"`, sheet/Metabase `"BMO1"`. (5) Apps Script v13 `doPost` hanya menulis kolom Fuel; `actual_volume`/`actual_distance` diabaikan. (6) combine mengirim `0` untuk sumber yang gagal → berpotensi menimpa data lama jadi 0. |
| **Fix** | opta.cjs: `Activity_Type COLLATE utf8mb4_general_ci = …`, `dateStrings: true` (buang opsi tak valid `readTimeout/writeTimeout`). combine.cjs: `normSite()` buang spasi; nilai tanpa sumber = `null`, bukan 0. Code.js (basis v13 yang ter-deploy, BUKAN HEAD lama): cari kolom volume/distance dari header, `writeCell()` lewati null & sel formula, ALL SITE: volume = SUM, distance = rata-rata tertimbang volume (rumus dicocokkan dgn data 1 Okt: 536575.3 / 2.236092). |
| **Verifikasi** | Sebelum: 43 baris ditulis, OPTA gagal, 45 baris OB/Coal volume+distance kosong. Sesudah: OPTA 45/40/45/45 baris, 96 baris dikirim, **80 ditulis**, FR Actual & Status terisi untuk semua baris yang ada volume+fuel. Mock test doPost lokal: fuel `null` tak menimpa 10730, ALL SITE vol 60907 / dist 1.38083 sesuai hitung manual. |
| **Pelajaran** | Versi HEAD Apps Script ≠ versi ter-deploy — selalu `clasp pull --versionNumber <N>` versi deployment aktif sebelum mengubah. Jangan kirim 0 untuk "tidak ada data". |
| **Log Keyword** | `Illegal mix of collations`, `Timed out while waiting for handshake`, `baris tidak ketemu di sheet`, `#DIV/0!`, `BMO 1` |
| **Deploy** | ✅ LIVE 2026-10-14 — Web App @14 (URL sama). Sisa `not_found` (16): BMO1\|MTN (OB & Coal) dan BMO1\|MTL, BMO1\|BUMA (Coal) belum punya baris di sheet — perlu ditambah manual bila mau dimonitor.