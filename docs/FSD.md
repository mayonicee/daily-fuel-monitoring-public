# FSD — Daily Fuel Monitoring (Functional Specification)

> Dokumen fungsional: **apa** yang dilakukan sistem, untuk siapa, dan dengan aturan apa.
> Detail teknis (stack, env var, cara run, endpoint) ada di [TSD.md](TSD.md).
> Semua klaim mengacu ke kode; yang tidak terbukti di kode ditandai `PERLU KONFIRMASI`.
> Terakhir diperbarui: 2026-12-11.

## 1. Ringkasan sistem

**Tujuan** (dianalisis dari kode — lihat Catatan Konteks): memantau efisiensi pemakaian solar
kontraktor tambang PT Berau Coal. Sistem membandingkan **Fuel Ratio (FR)** aktual — liter per bcm
untuk Overburden (OB), liter per ton untuk Coal Getting — terhadap benchmark per site–kontraktor,
harian dan bulanan, supaya kontraktor/site yang boros terhadap benchmark cepat terlihat. Di level
unit dan operator, sistem juga menyoroti kualitas data laporan fuel (kelengkapan & temuan janggal).

Komponen:

| Komponen | Path | Fungsi |
|---|---|---|
| Autofill Google Sheet | [apps-script/sheet-autofill/Code.js](../apps-script/sheet-autofill/Code.js) | Mengisi kolom aktual (volume, distance, fuel) di tab `OB` & `Coal` dari Metabase, terjadwal |
| Dashboard web | [apps/fr-dashboard/index.html](../apps/fr-dashboard/index.html), [apps/fr-dashboard/fuel.html](../apps/fr-dashboard/fuel.html) | Menampilkan FR Monthly / Daily (dari sheet) dan Per Unit (dari Metabase) |

Penerus handover: akun GitHub `akbarfadhilla` (lihat [docs/handover.md](handover.md)).
Produksi: https://fuel-monitoring-ten.vercel.app.

### Status implementasi

| Fitur | Status | Sumber |
|---|---|---|
| Autofill OB/Coal dari Metabase (manual via menu) | Selesai, terverifikasi sync manual 2026-12-01 (CHANGELOG Fix #4) | `apps-script/sheet-autofill/Code.js` |
| Jadwal otomatis autofill 07:00/12:00/17:00 WITA | Selesai — berjalan (dikonfirmasi user 2026-12-11) | `menuInstallTriggers`, `Code.js:82` |
| Page Monthly | Selesai | `index.html` (`parseMonthly`, `render`) |
| Page Daily | Selesai | `index.html` (`parseDaily`, `periodCtx`) |
| Page Per Unit (dashboard Metabase) | Selesai | `fuel.html` via iframe (`index.html`, bagian "Per Unit") |
| Tab Kelengkapan Data | Selesai (agregasi di SQL Metabase #44) | `fuel.html` (`loadCompleteness`, `renderCompleteness`) |
| Tab Warning / Temuan Data | Selesai (deteksi di SQL Metabase #47) | `fuel.html` (`loadWarnings`) |
| `doGet` di sheet-autofill (sajikan data sebagai Web App) | **Ada di kode, tidak di-deploy, tidak dipakai dashboard** (CHANGELOG Fix #4/#5) | `apps-script/sheet-autofill/Code.js:371` |
| ~~Web App lama + sheet `.xlsx` lama sebagai cadangan data~~ | **Dihapus 2026-12-11** — kode `apps-script/fr-webapp-legacy/` dan jalur cadangan di `api/sheet.js` & `index.html` dibuang | — |
| ~~Mode demo (data palsu, `DEMO_MODE`)~~ | **Dihapus 2026-12-11** dari `fuel.html` | — |

## 2. Peran pengguna & hak akses

Tidak ada login, guard, middleware, atau role di kode.

| Pengguna | Akses | Bukti |
|---|---|---|
| Siapa pun yang punya URL dashboard | Melihat semua page (Monthly, Daily, Per Unit) | Tidak ada auth di `index.html`/`fuel.html`/`api/*.js` |
| Siapa pun yang punya link Google Sheet | Viewer (wajib, karena dashboard membaca export CSV publik) | `apps/fr-dashboard/api/sheet.js` (komentar kepala) |
| Editor Google Sheet (akun intern) | Menu **Fuel Sync**: sync manual, sync rentang, pasang/hapus jadwal, atur API key, lihat hasil sync | `onOpen`, `apps-script/sheet-autofill/Code.js:51` |
| Admin Metabase (Pak Abi Nubli) | Membuat/mencabut API key Metabase | di luar repo |
| Pembuat Question Metabase (akun intern) | Mengubah SQL Question #40–#49 | di luar repo |

Batas keamanan di kode bukan per-user, melainkan per-endpoint: proxy Metabase hanya
meneruskan `/api/card/*/query/json` dan `/api/public/card/*/query/json`
(`apps/fr-dashboard/api/mb.js`, `apps/fr-dashboard/serve.py` `ALLOWED_PREFIXES`).

## 3. Fitur & alur utama

### 3.1 Autofill sheet (tab OB & Coal)

- **Pemicu:** menu *Fuel Sync → Sync sekarang* / *Sync rentang tanggal…*, atau trigger waktu `syncOtomatis` (`Code.js:113`).
- **Input:**
  - Fuel usage aktual: Metabase Question #49 (parameter `start_date`, `end_date`) — `fetchFuel_`, `Code.js:196`.
  - Volume & distance aktual: SQL langsung ke replika OPTA (Metabase database 15), parameter OPTA 1/7/3/8 — `fetchOpta_`, `optaSql_`, `Code.js:206-253`.
- **Rentang otomatis:** dari awal bulan "kemarin" atau 7 hari terakhir (mana yang lebih awal) s/d kemarin (`autoRange_`, `Code.js:452`).
- **Aturan bisnis / validasi:**
  - Hanya mengisi baris yang **sudah ada** di sheet, dicocokkan dengan kunci Tanggal + Site + Kontraktor. Site dinormalisasi tanpa spasi & huruf besar ("BMO 1" = "BMO1") (`normSite_`, `Code.js:258`).
  - Nilai kosong di sumber dilewati — isi sel lama tidak ditimpa; sel berisi formula tidak pernah ditimpa (`setCell_`, `Code.js:314`).
  - Material selain OB/Coal diabaikan (`combine_`, `Code.js:279`).
  - Riwayat edit di replika OPTA: diambil versi `updated_at` terakhir per transaksi/detail (`optaSql_`).
  - Baris **ALL SITE** per tanggal dihitung ulang: fuel & volume = SUM, distance = rata-rata tertimbang volume (`updateAllSiteRow_`, `Code.js:342`).
  - Distance > 25 km (OB) atau > 60 km (Coal) tetap ditulis, tetapi dilaporkan sebagai peringatan "kemungkinan meter" (`CONFIG.maxDistanceKm`, `Code.js:43`, `Code.js:138`).
  - Satu sync pada satu waktu (LockService 30 detik) (`Code.js:125`).
- **Output:** sel di tab OB/Coal diperbarui; ringkasan disimpan di Script Property `LAST_SYNC` dan bisa dilihat lewat menu *Lihat hasil sync terakhir*.
- **Error handling:** kegagalan OPTA atau Fuel dicatat terpisah; sync tetap menulis sumber yang berhasil. Error dilempar hanya bila ada error **dan** tak ada sel yang ditulis (`Code.js:169`). Baris sumber tanpa pasangan di sheet dicatat sebagai `notFound` (maks. 40 disimpan).

### 3.2 Page Monthly (`index.html`)

- **Pemicu:** buka dashboard (default) atau `#monthly`.
- **Input:** tab `Monthly` sheet lewat `/api/sheet`. Header bulan Jan–Dec dicari di 20 baris teratas; baris dikenali dari label `ob actual`, `ob fuel usage actual`, `ob fuel usage benchmark` (dan padanan `coal …`) (`parseMonthly`).
- **Tampilan:** KPI deviasi fuel (boros/hemat/net, liter), heatmap per site/kontraktor × bulan, mode **FR** atau **Fuel Usage (ribu L)**, filter site, pilih bulan / preset Q1–Q4 / FY, material OB atau Coal Getting.
- **Aturan:**
  - Baris `ALL …` dan kontraktor `MTN C2HS`, `MTN C2HT` disembunyikan karena sudah tergabung di `MTN C2HST` — permintaan mentor (Fadhilla Akbar) (`EXCLUDE`, `index.html`).
  - Status sel: **Over Benchmark**, **Sesuai Benchmark**, **Tanpa Benchmark**, **Belum aktual** (`ST`, `index.html`).
  - Intensitas warna mengikuti deviasi relatif: ≤2%, ≤5%, ≤10%, >10% (`shade`, `index.html`).

### 3.3 Page Daily (`index.html`)

- **Input:** tab `OB` & `COAL` (`parseDaily`).
- **Tampilan:** KPI + grafik FR / fuel usage harian per bulan, preset minggu W1–W5 dan MTD, filter site & kontraktor.
- **Aturan:** baris harian yang belum punya volume (kolom G) maupun fuel aktual (kolom I) dibuang di server (`tabToRows`, `apps/fr-dashboard/api/sheet.js`).

### 3.4 Perilaku data dashboard (Monthly & Daily)

- Data terakhir disimpan di localStorage (`bc-fuel-sheet-v1`) dan ditampilkan instan saat dibuka, lalu diperbarui.
- Tombol **Refresh** mengambil data baru (`fresh=1`); di page Per Unit tombol ini memicu refresh di dalam iframe.
- Auto-refresh tiap 5 menit hanya saat tab browser aktif; saat kembali ke tab langsung refresh.
- Satu-satunya sumber: `/api/sheet` (`DATA_URLS`, `index.html`). Bila gagal tetapi ada data lama di browser: status "Gagal refresh — menampilkan data terakhir"; bila tak ada data lama: kotak "Data tidak dapat dimuat".
- Pilihan page/material/mode/site diingat di localStorage (`bc-fuel-ui-v2`).

### 3.5 Page Per Unit (`fuel.html`, di-embed `?embed=1`)

Tiga tab, semua membaca Metabase lewat proxy `/mb`:

| Tab / section | Question Metabase | Fungsi di `fuel.html` |
|---|---|---|
| Opsi filter (site, kontraktor, aktivitas, model, lambung) | #40 `get_fuel_filter_options` | `fetchFilterOptionsOnce` |
| Fuel Ratio — OB & Coal Loading/Hauling | #43 `get_fuel_ratio_filtered` | `loadData` |
| Fuel Consumption — Unit Support | #41 `get_fuel_support_filtered` | `loadSupport` |
| Fuel Consumption — LV, Bus, Manhaul | #42 `get_fuel_lv_filtered` | `loadLv` |
| Fuel Ratio Per Unit | #45 `get_fuel_unit_filtered` | `loadUnits` |
| Fuel Ratio Per Operator | #46 `get_fuel_operator_filtered`, #48 `get_operator_list` | `loadOperators` |
| Kelengkapan Data | #44 `get_fuel_completeness_filtered` | `loadCompleteness` |
| Warning / Temuan Data | #47 `get_fuel_warnings_filtered` | `loadWarnings` |

- **Filter umum:** site, kontraktor, aktivitas, equipment model, nomor lambung (operator di section Per Operator), rentang tanggal.
- **Default tanggal:** 1 April 2026 s/d kemarin — permintaan mentor (Fadhilla Akbar) (`OPEN_DEFAULT_START`, `fuel.html`).
- **Default aktivitas** bila tak dipilih (parameter wajib di Metabase): OB Loading/Hauling, Coal Loading Pit/PTR/ROM/RTC, Coal Hauling/PTC/PTR/RTC (`DEFAULT_AKTIVITAS`, `fuel.html`).
- **Kombinasi kontraktor–site yang sah** (selain ini disembunyikan dari Kelengkapan, Warning, Support, LV): BUMA→BMO1/LMO, FAD→LMO, KDC→BMO1, MTL→BMO1, MTN→SMO, PAMA→BMO2/GMO, BAR→BMO3 (`VALID_CONTRACTOR_SITES`, `fuel.html`). Bila ada kontrak baru, daftar ini diperbarui oleh pemegang project setelah handover.
- **Kelengkapan Data:** jumlah record lengkap/total per site × material × kelompok aktivitas (Hauling, Loading, Support, Support Other Company — `COMPLETENESS_PARAMS`) dihitung di SQL Question #44; browser hanya memetakan & menampilkan (`fetchCompletenessAggregatedViaRpc`, `wideCompletenessRowsToGroups`). Definisi "record lengkap" ada di SQL #44, tidak di repo. Tanggal data terakhir ditandai **stale** relatif ke tanggal filter (atau hari ini) (`isLastDateStale`).
- **Warning — 5 jenis temuan**, aturan dan ambangnya didefinisikan mentor (Fadhilla Akbar) dan dihitung di SQL Question #47 (tidak di repo): Unit Ganda, HM/Odometer 0, Closing Stock melebihi kapasitas, Fuel Burn melebihi baseline, Pengisian Fuel melebihi kapasitas. Tabel bisa difilter per kolom dan dicari; kontraktor BAR diurutkan paling bawah (`sortWarningsBarLast`).
- **Error handling:** pesan error Metabase ditampilkan per section beserta petunjuk (`mbErrorHint`); retry otomatis kecuali 400/404 (`mbQuery`); hasil kosong menampilkan petunjuk rentang tanggal (`noDataHint`).

## 4. Batasan, workaround, fitur belum selesai

- **Baris sheet harus sudah ada.** Autofill tidak membuat baris baru; kombinasi yang belum punya baris hanya dilaporkan `notFound` (mis. BMO1|MTN, BMO1|MTL, BMO1|BUMA — CHANGELOG Fix #1).
- **Sheet wajib publik (viewer via link).** Bila dibuat privat, `/api/sheet` mengembalikan 502 dan dashboard hanya menampilkan data terakhir di browser — tidak ada sumber cadangan lagi.
- **Workaround proxy lama:** bila `MB_API_KEY` kosong di Vercel, request Per Unit diteruskan ke `fuel-monitoring-dashboard.vercel.app/mb` (`api/mb.js`). `MB_API_KEY` sudah terisi, jadi jalur ini praktis tidak terpakai.
- **Tag ID Metabase di-hardcode** di `MB_CARDS` (`fuel.html`). Bila SQL Question diedit dan tag dibuat ulang, filter bisa diam-diam terlewat.
- **Logika Warning & Kelengkapan sepenuhnya di SQL Metabase.** Salinan backup ada di `docs/metabase-sql/` (44 = Kelengkapan, 47 = Warning); sumber kebenaran tetap Metabase.
- **Distance tak wajar tidak dikoreksi otomatis**, hanya dilaporkan untuk dikoreksi di OPTA.

## 5. Glosarium

Istilah bisnis yang muncul di dashboard & sheet. Istilah platform (Metabase Question, Apps Script, trigger,
clasp, Vercel) dijelaskan langkah demi langkah di [TSD §11](TSD.md#11-panduan-platform-untuk-penerus-yang-belum-pernah-memakainya).

| Istilah | Arti di project ini | Sumber |
|---|---|---|
| **Fuel Ratio (FR)** | Fuel usage ÷ volume produksi. OB: liter/bcm; Coal Getting: liter/ton | `MATS`, `index.html` |
| **OB (Overburden)** | Lapisan tanah/batuan penutup yang dipindahkan; volume dalam **bcm** (bank cubic meter) | `MATS`, `Code.js` |
| **Coal Getting (CG)** | Pengambilan batubara; volume dalam **ton**. Tab sheet bernama `Coal`/`COAL` | `MATS`, `index.html` |
| **Benchmark** | Fuel usage acuan (target) per site–kontraktor per bulan, baris `… fuel usage benchmark` di tab Monthly | `parseMonthly` |
| **Over / Sesuai Benchmark** | FR aktual di atas / tidak di atas benchmark; "Tanpa Benchmark" = benchmark kosong; "Belum aktual" = aktual kosong | `ST`, `index.html` |
| **Boros / Hemat** | Selisih fuel aktual − benchmark: positif = boros, negatif = hemat (KPI Monthly) | `render`, `index.html` |
| **Site** | Area tambang, kode mis. BMO1, BMO2, BMO3, LMO, SMO, GMO. "BMO 1" (OPTA) = "BMO1" (sheet) | `VALID_CONTRACTOR_SITES`, `normSite_` |
| **Kontraktor** | Perusahaan mitra pelaksana, kode mis. BUMA, PAMA, MTN, MTL, KDC, FAD, BAR | `VALID_CONTRACTOR_SITES` |
| **ALL SITE** | Baris total per tanggal di tab OB/Coal: fuel & volume dijumlah, distance rata-rata tertimbang volume | `updateAllSiteRow_` |
| **Distance** | Jarak angkut rata-rata (km) — dari OPTA | `optaSql_` |
| **OPTA** | Sistem sumber data volume & distance produksi; dibaca dari replikanya di Metabase (database 15 "OLAP OPTA") | `sheet-autofill/Code.js` |
| **Fuel usage aktual** | Liter solar terpakai, dari Metabase Question #49 | `fetchFuel_` |
| **Nomor lambung** | Nomor identitas unit alat berat/kendaraan | `fuel.html` |
| **HM (Hour Meter)** | Jam operasi mesin; dipakai unit berbasis jam. Unit Bus, Light Vehicle, Manhaul memakai **odometer** (km) | `ODO_EQUIPMENT_TYPES`, `fuel.html` |
| **Unit Support** | Alat pendukung (bukan loading/hauling); konsumsi dalam L/Hr | `loadSupport`, `fuel.html` |
| **LV / Bus / Manhaul** | Kendaraan ringan & angkut orang; konsumsi dalam L/Km | `loadLv`, `fuel.html` |
| **Aktivitas** | Jenis pekerjaan unit, mis. OB Loading, OB Hauling, Coal Hauling PTR | `DEFAULT_AKTIVITAS`, `fuel.html` |
| **Kelengkapan Data** | Persentase record laporan fuel yang terisi lengkap, per site × material × kelompok aktivitas | §3.5 |
| **Stale** | Tanggal data terakhir sebuah kombinasi tertinggal dari tanggal acuan | `isLastDateStale`, `fuel.html` |
| **Unit Ganda** | Nomor lambung yang sama muncul lebih dari sekali pada tanggal + shift yang sama | §3.5, SQL #47 |
| **Closing Stock / Pengisian Fuel melebihi kapasitas** | Stok akhir / pengisian solar melebihi kapasitas tangki unit | §3.5, SQL #47 |
| **Fuel Burn melebihi baseline** | Konsumsi per jam/km melebihi baseline unit | §3.5, SQL #47 |
| **Metabase Question** | Query tersimpan di Metabase yang dipanggil dashboard/autofill lewat nomornya (#40–#49) | TSD §11.1 |

## Catatan Konteks & Keputusan

<!-- Bagian ini diisi/diklarifikasi manual oleh user. Agen TIDAK BOLEH menimpa atau menghapus isinya; hanya boleh menambah. -->

- 2026-12-11 — Domain produksi: `fuel-monitoring-ten.vercel.app`.
- 2026-12-11 — `MB_API_KEY` sudah terisi di Vercel akun akbarfadhilla.
- 2026-12-11 — Pemilik sheet autofill & pemasang trigger: akun intern.
- 2026-12-11 — Question Metabase dibuat oleh akun intern; API key Metabase dibuat oleh admin Metabase (Pak Abi Nubli).
- 2026-12-11 — Akses dashboard: publik bagi siapa pun yang punya URL (tanpa login), disengaja.
- 2026-12-11 — Tujuan project: user meminta agen menganalisis sendiri; rumusan di §1 berasal dari analisis kode.
- 2026-12-11 — Trigger autofill otomatis: berjalan.
- 2026-12-11 — `EXCLUDE` MTN C2HS/C2HT (digabung ke MTN C2HST) dan tanggal default 1 April 2026: permintaan mentor (Fadhilla Akbar).
- 2026-12-11 — Kombinasi kontraktor–site: bila ada kontrak baru, diubah oleh pemegang project setelah handover.
- 2026-12-11 — Aturan & ambang 5 jenis Warning: didefinisikan mentor (Fadhilla Akbar).
- 2026-12-11 — Web App lama & sheet lama: tidak dipakai lagi; kode cadangan dihapus dari repo. Catatan: Web App ter-deploy membaca sheet `.xlsx` lama berawalan `1BtX3fHG…` (CHANGELOG Fix #5), bukan `DEFAULT_SPREADSHEET_ID` di kode.
- 2026-12-11 — Mode demo (`DEMO_MODE`) dihapus dari `fuel.html`.

### PERLU KONFIRMASI

- PERLU KONFIRMASI: Apakah rumusan tujuan di §1 sudah tepat (siapa pemakai utama dashboard, keputusan apa yang diambil)?
- PERLU KONFIRMASI: Deployment Web App lama (akun Google lama) sudah dinonaktifkan dan sheet `.xlsx` lama sudah diarsipkan? (Tindakan manual di luar repo. Dicek 2026-12-11: Web App masih hidup dan menjalankan kode lama, bukan kode autofill — cara Archive di TSD §11.2.)
- PERLU KONFIRMASI: Kepanjangan/pemilik sistem OPTA, dan kepanjangan kode site (BMO, LMO, SMO, GMO) & kontraktor (BUMA, PAMA, MTN, …) untuk glosarium.
