# TSD — Daily Fuel Monitoring (Technical Specification)

> Dokumen teknis: stack, struktur, cara run, env var, data, endpoint, integrasi.
> Perilaku fungsional & aturan bisnis ada di [FSD.md](FSD.md). Serah terima aset/akun ada di [handover.md](handover.md).
> Riwayat bug ada di [../CHANGELOG_FIXES.md](../CHANGELOG_FIXES.md).
> Terakhir diperbarui: 2026-12-11.

## 1. Tech stack & versi

| Lapisan | Teknologi | Versi / sumber |
|---|---|---|
| Frontend | HTML + CSS + JavaScript vanilla, tanpa build step & tanpa framework | `apps/fr-dashboard/index.html`, `apps/fr-dashboard/fuel.html` |
| Grafik | Chart.js (CDN cdnjs) | 4.4.1 — `apps/fr-dashboard/fuel.html` (`<script src=…chart.umd.js>`) |
| Font | Google Fonts (CDN) | `apps/fr-dashboard/index.html` `<head>` |
| Serverless | Vercel Functions, Node.js ES module, `fetch` bawaan | `apps/fr-dashboard/package.json` (`"type": "module"`, **tanpa dependency**). Versi Node tidak dipatok di repo; kode butuh **Node ≥ 18** (`fetch` global). Setting Vercel saat ini: **Node.js 26.x** (dikonfirmasi user 2026-12-11; lihat di Vercel → project `daily-fuel-monitoring` → **Settings → Build and Deployment → Node.js Version**) |
| Server lokal | Python 3.8+ standard library (`http.server`, `urllib`) | `apps/fr-dashboard/serve.py`, `apps/fr-dashboard/run.bat` |
| Otomasi sheet | Google Apps Script, runtime V8, timezone `Asia/Makassar` | `apps-script/sheet-autofill/appsscript.json` |
| Deploy Apps Script | `clasp` (dari folder `apps-script/sheet-autofill`) | `apps-script/sheet-autofill/.clasp.json` |
| Sumber data | Metabase OSS (komentar kode: v0.63) di `https://metabase.beraucoal.co.id`; Google Sheets | `fuel.html` (blok "KONEKSI METABASE"), `api/sheet.js` |

Tidak ada `node_modules`, lockfile, bundler, linter, atau test runner.

## 2. Peta folder

```
/
├─ apps/fr-dashboard/          Dashboard web — Root Directory project Vercel
│  ├─ index.html               Page Monthly / Daily / Per Unit (shell)
│  ├─ fuel.html                Dashboard Per Unit (Metabase), di-embed ?embed=1
│  ├─ api/sheet.js             Vercel function: data sheet (CSV export → JSON)
│  ├─ api/mb.js                Vercel function: proxy Metabase (allowlist)
│  ├─ vercel.json              Rewrite /mb/* → /api/mb, /api/sheet
│  ├─ serve.py, run.bat        Server lokal :8765 + proxy /mb + /api/sheet → produksi
│  └─ assets/berau-logo.png
├─ apps-script/
│  └─ sheet-autofill/          Apps Script terikat Google Sheet — mengisi tab OB & Coal
├─ docs/                       FSD, TSD, handover
│  └─ metabase-sql/            Backup SQL Question Metabase #40–#49 (<id>_<kunci>.sql)
├─ handoffs/                   Catatan pekerjaan lintas sesi yang masih berjalan
├─ CHANGELOG_FIXES.md          Riwayat perbaikan bug terverifikasi
├─ CLAUDE.md, AGENTS.md        Instruksi agen (aturan auto-sync FSD/TSD)
└─ README.md
```

`apps-script/fr-webapp-legacy/` (Web App lama) **dihapus 2026-12-11**; isinya masih ada di riwayat git (`git show 669ccd0:apps-script/fr-webapp-legacy/Code.js`).

Aturan struktur: `index.html`, `fuel.html`, dan `api/` harus tetap di root `apps/fr-dashboard/` — dipindah ke subfolder akan mematahkan routing & iframe (`apps/fr-dashboard/README.md`).

## 3. Arsitektur

```mermaid
flowchart TD
  subgraph MB[Metabase metabase.beraucoal.co.id]
    Q49[Question #49 fuel usage]
    OPTA[(DB 15 OLAP OPTA replika)]
    Q40[Question #40–#48<br/>tabel fuel_equipment]
  end
  AF[apps-script/sheet-autofill/Code.js<br/>trigger 07/12/17 WITA + menu Fuel Sync]
  SHEET[(Google Sheet<br/>tab Monthly, OB, Coal)]
  Q49 -->|POST /api/card/49/query/json| AF
  OPTA -->|POST /api/dataset native SQL| AF
  AF -->|setValues| SHEET
  subgraph VER[Vercel apps/fr-dashboard]
    SJ[api/sheet.js]
    MJ[api/mb.js]
    IDX[index.html]
    FU[fuel.html ?embed=1]
  end
  SHEET -->|export CSV publik| SJ
  IDX -->|GET /api/sheet| SJ
  IDX -->|iframe| FU
  FU -->|POST /mb/api/card/:id/query/json| MJ
  MJ -->|X-Api-Key| Q40
```

Ringkas: **tulis** terjadi hanya di Apps Script (`sheet-autofill`) ke Google Sheet; dashboard **hanya membaca** — sheet lewat `api/sheet.js`, Metabase lewat proxy `api/mb.js` (karena Metabase OSS tidak mengirim header CORS — komentar kepala `api/mb.js`).

## 4. Menjalankan lokal dari nol

**Prasyarat:** Python 3.8+ di PATH; API key Metabase (minta ke admin Metabase); akses jaringan ke `metabase.beraucoal.co.id` dan `fuel-monitoring-ten.vercel.app`.

1. Clone repo, masuk ke `apps/fr-dashboard/`.
2. Buat file `mb_api_key.txt` berisi API key Metabase saja (file ini di-ignore git), **atau** set env `MB_API_KEY`.
3. Jalankan `run.bat` (Windows) atau `python serve.py`. Server di `http://localhost:8765` (`PORT` bisa diubah).
4. Tidak ada install dependency, migrasi, atau seed.

**Verifikasi:**
- `http://localhost:8765/` terbuka; console server mencetak "API key: terpasang".
- `http://localhost:8765/api/sheet` mengembalikan JSON `"ok":true`. Lokal, `serve.py` **meneruskan** request ini ke `SHEET_API_URL` (default produksi), karena `api/sheet.js` hanya jalan di Vercel. Artinya perubahan pada `api/sheet.js` baru teruji setelah di-deploy (preview/produksi), atau dengan menjalankan handler-nya langsung lewat Node.
- Page Per Unit memuat tabel (proxy `/mb` + API key bekerja).

**Apps Script:** edit `apps-script/sheet-autofill/Code.js`, lalu `clasp push` dari folder itu (jalankan clasp lewat PowerShell; path berspasi rusak di Git Bash — `README.md`). Fungsi diuji lewat menu *Fuel Sync* di sheet.

**Deploy dashboard:** push ke `main` di `github.com/akbarfadhilla/daily-fuel-monitoring` → Vercel auto-deploy (Framework preset *Other*, tanpa build command, Root Directory `apps/fr-dashboard`). Verifikasi: `curl https://fuel-monitoring-ten.vercel.app/api/sheet` mengembalikan `"ok":true`.

## 5. Env var & konfigurasi rahasia

Tidak ada `.env.example` di repo. Nilai asli **tidak** ditulis di sini.

| Nama | Wajib? | Dipakai oleh | Fungsi | Contoh aman |
|---|---|---|---|---|
| `MB_API_KEY` (env Vercel) | Wajib untuk Per Unit | `apps/fr-dashboard/api/mb.js` | Header `X-Api-Key` ke Metabase | `mb_xxxxxxxx` |
| `METABASE_URL` | Opsional | `api/mb.js`, `serve.py` | Base URL Metabase; default `https://metabase.beraucoal.co.id` | — |
| `MB_FALLBACK_PROXY` | Opsional | `api/mb.js` | Proxy cadangan bila `MB_API_KEY` kosong; default `https://fuel-monitoring-dashboard.vercel.app/mb`; string kosong = mati | `""` |
| `MB_API_KEY` (env lokal) / `mb_api_key.txt` | Wajib lokal untuk Per Unit | `serve.py`, `run.bat` | Sama seperti di atas, untuk server lokal | `mb_xxxxxxxx` |
| `SHEET_API_URL` | Opsional | `serve.py` | Tujuan penerusan `/api/sheet` lokal; default `https://fuel-monitoring-ten.vercel.app/api/sheet` | URL preview Vercel |
| `PORT` | Opsional | `serve.py` | Port lokal, default 8765 | `8765` |
| Script Property `MB_API_KEY` | Wajib | `apps-script/sheet-autofill/Code.js` | API key Metabase untuk autofill; diisi via menu *Atur API key Metabase* | `mb_xxxxxxxx` |
| Script Property `LAST_SYNC` | Otomatis | `sheet-autofill/Code.js` | Ringkasan JSON sync terakhir (ditulis script) | — |
| ~~Script Property `OPTA_SHARED_SECRET`, `SPREADSHEET_ID`~~ | Usang | (Web App lama, dihapus 2026-12-11) | — | — |

Konfigurasi non-rahasia yang di-hardcode: ID sheet & gid tab (`api/sheet.js`, `SPREADSHEET_ID`/`TABS`), daftar Question & tag ID Metabase (`MB_CARDS`, `fuel.html`), `CONFIG` autofill (`sheet-autofill/Code.js:30-44`).

## 6. Skema data

Tidak ada database atau migrasi milik repo ini. Data inti tersimpan di Google Sheet dan Metabase.

### 6.1 Google Sheet (ID di `apps/fr-dashboard/api/sheet.js`, `SPREADSHEET_ID`)

| Tab | gid | Bentuk | Dibaca/ditulis oleh |
|---|---|---|---|
| `Monthly` | `1995685421` | Header bulan `Jan`…`Dec` (≤20 baris teratas), kolom `Satuan`; tiap site–kontraktor punya baris metrik `ob actual`, `ob fuel usage actual`, `ob fuel usage benchmark` (dan `coal …`). Site & kontraktor 2 dan 1 kolom di kiri kolom metrik. | baca: `index.html` `parseMonthly` |
| `OB` | `1118271256` | Harian: kol A Tanggal, B Site, C Kontraktor; header dikenali dari teks: `… Actual` (volume), `… Distance Actual`, `… Fuel … Actual`; kolom G = volume aktual, I = fuel aktual (dipakai filter); baris `ALL SITE` per tanggal | tulis: `sheet-autofill` `loadSheet_`; baca: `index.html` `parseDaily` |
| `Coal` / `COAL` | `1357791538` | Sama dengan OB (nama tab dicocokkan tanpa beda huruf besar/kecil) | sama |

Kunci baris: `Tanggal|Site|Kontraktor` (site tanpa spasi, huruf besar). Kolom target dicari dari header, bukan huruf kolom tetap — kecuali filter kolom G/I di `api/sheet.js` dan `dashboardData_`.

### 6.2 Respons `/api/sheet`

```json
{ "ok": true, "updated": "<ISO>", "source": "google-sheet", "spreadsheet": "<id>",
  "sheets": { "Monthly": [[...]], "OB": [[...]], "COAL": [[...]] } }
```
Gagal: HTTP 502 `{ "ok": false, "error": "gagal membaca Google Sheet: …" }`.
Sel tanggal → `yyyy-MM-dd`, angka → Number (pemisah ribuan & format akuntansi `(x)` dibuang, `-` → 0), teks lain apa adanya (`convertCell`, `api/sheet.js`).

### 6.3 Metabase

- Question #40–#49 tersimpan di database Metabase id 10 **"OLAP Datamart"** (Postgres); #40–#48 membaca tabel `public.fuel_equipment` (komentar blok "KONEKSI METABASE", `fuel.html`). Diverifikasi via `GET /api/card/<id>` 2026-12-11. SQL Question **tidak** ada di repo; agregasi (rasio, kelengkapan, warning) terjadi di SQL. Nama kolom hasil dinormalisasi ke snake_case di `mbNormRow` (`fuel.html`). Tag ID parameter tiap Question ada di `MB_CARDS`.
- Question #49: fuel usage → `{ tanggal, site, contractor, material, actual_fuel_usage_liter }` (`sheet-autofill/Code.js:195`).
- Database 15 (replika OPTA, skema `optadb_live`): `transaction_data_actual` (header: `transaction_id, periode, site_id, company_id, type_id, updated_at`), `transaction_detail_data_actual` (`detail_id, transaction_id, parameter_id, nilai, updated_at`), `opta_m_sites`, `opta_m_contractors`. Relasi: detail → header via `transaction_id`; header → site/kontraktor via `site_id`/`company_id`. Filter `type_id = 1`, parameter 1/7/3/8 (`optaSql_`, `Code.js:227`).

## 7. Endpoint, job & CLI

| Nama | Path file | Input | Output |
|---|---|---|---|
| `GET /api/sheet[?fresh=1]` | `apps/fr-dashboard/api/sheet.js` | `fresh` = bypass cache CDN | JSON §6.2; cache `s-maxage=60, stale-while-revalidate=300` bila tanpa `fresh`; 502 `no-store` bila export CSV gagal |
| `GET/POST /mb/<path>` → `/api/mb?path=` | `apps/fr-dashboard/api/mb.js`, `vercel.json` | Hanya `/api/card/*/query/json` atau `/api/public/card/*/query/json`; body form `parameters`, `format_rows` | Respons Metabase apa adanya; 403 path lain, 405 method lain, 502 jaringan |
| `python serve.py` | `apps/fr-dashboard/serve.py` | env `MB_API_KEY`, `METABASE_URL`, `SHEET_API_URL`, `PORT` | Static file + proxy `/mb/` (allowlist sama) + `/api/sheet` diteruskan ke `SHEET_API_URL`, di 127.0.0.1 |
| `run.bat` | `apps/fr-dashboard/run.bat` | — | Cek Python & key, jalankan `serve.py`, buka browser |
| Trigger `syncOtomatis` | `apps-script/sheet-autofill/Code.js:113` | — (rentang `autoRange_`) | Tulis sel OB/Coal, `LAST_SYNC` |
| `syncRange(from, to)` | `sheet-autofill/Code.js:124` | `YYYY-MM-DD` inklusif | Objek hasil `{written, unchanged, notFound, warnings, errors, …}` |
| Menu *Fuel Sync* (`onOpen`) | `sheet-autofill/Code.js:51` | UI sheet | Sync, pasang/hapus trigger, atur key, lihat hasil |
| `doGet ?action=dashboard` (autofill) | `sheet-autofill/Code.js:371` | `fresh=1` | JSON format §6.2 — **tidak di-deploy, tidak dipakai** |
| ~~`doGet`/`doPost` Web App lama~~ | ~~`apps-script/fr-webapp-legacy/Code.js`~~ | — | **Dihapus 2026-12-11** |

## 8. Integrasi eksternal & titik gagal

| Integrasi | Dipakai oleh | Titik gagal & gejala |
|---|---|---|
| Metabase API (`/api/card/:id/query/json`, `/api/dataset`) | `api/mb.js`, `serve.py`, `sheet-autofill` | API key dicabut/kedaluwarsa → 401/403 di Per Unit & error sync; query lama → timeout (`57014`, ditangani `mbErrorHint`); `/api/dataset` dibatasi 2000 baris → query OPTA dipecah per 150 hari (`maxDaysPerOptaQuery`) |
| Tag ID template Metabase | `MB_CARDS`, `CONFIG.fuelParamIds` | SQL Question diedit → tag ID baru → filter diam-diam diabaikan; ambil ulang dari `GET /api/card/{id}` |
| Google Sheets export CSV | `api/sheet.js` | Sheet dibuat privat / respons bukan `text/csv` → 502; dashboard hanya menampilkan cache browser |
| Trigger Apps Script | `sheet-autofill` | Trigger milik akun pemasang (akun intern); bila akun kehilangan akses, sync berhenti diam-diam — cek menu *Lihat hasil sync terakhir* |
| Vercel | dashboard | Root Directory salah → routing & `/api/*` patah |
| `fuel-monitoring-dashboard.vercel.app/mb` | `api/mb.js` (fallback) | Milik akun lama; hanya dipakai bila `MB_API_KEY` kosong |
| Deploy produksi (untuk lokal) | `serve.py` `/api/sheet` | Produksi down → Monthly/Daily lokal ikut gagal; arahkan `SHEET_API_URL` ke preview |
| CDN cdnjs & Google Fonts | `fuel.html`, `index.html` | CDN diblokir jaringan kantor → grafik Per Unit tidak tampil |

## 9. Known issues & utang teknis

- `sheet-autofill/Code.js:362-365` berkomentar path lama (`fr-dashboard/apps-script/Code.js`); `doGet`-nya tidak terpakai, dan `syncRange` masih menghapus cache `dashboard:n` milik `doGet` itu.
- `fuel.html`: wrapper kompatibilitas Supabase `fetchAllRpcRows`/`rpcRetry` masih dipakai sebagai lapisan tipis di atas `mbQuery`.
- `fuel.html` (`fetchWarningsViaRpc`) berkomentar merujuk `card47_warnings.sql` "di repo ini" — file itu tidak ada di repo (hanya di arsip `Full Project/Daily Fuel Monitoring.zip`, lihat §11.1).
- Tanggal default `OPEN_DEFAULT_START = '2026-04-01'` di-hardcode (`fuel.html`).
- `fuel.html` ±2.9k baris dalam satu file; tidak ada test otomatis sama sekali.
- SQL Question #40–#49 hanya dibackup manual di `docs/metabase-sql/` (2026-12-11); tidak ada sinkron otomatis, jadi backup bisa tertinggal bila SQL diedit di Metabase tanpa memperbarui file.
- Distance OPTA dalam satuan meter hanya dilaporkan, tidak dinormalisasi.

## 10. Urutan kerja aman — 2 minggu pertama

1. **Hari 1–2 — baca & akses:** README, FSD, TSD, `docs/handover.md`, CHANGELOG (judul saja). Pastikan punya akses editor sheet, akses Vercel `akbarfadhilla`, dan API key Metabase lokal.
2. **Hari 2–3 — jalankan lokal:** `run.bat`, cek Monthly/Daily dan Per Unit memuat data; `curl` `/api/sheet` produksi.
3. **Hari 3–4 — cek autofill:** di sheet buka *Fuel Sync → Lihat hasil sync terakhir*; pastikan waktu `at` berganti 3× sehari.
4. **Minggu 1 — perubahan kecil dulu:** ubah dokumen/komentar (mis. komentar basi di §9), push, verifikasi deploy Vercel. Jangan ubah `MB_CARDS` tanpa mengambil tag ID terbaru dari Metabase.
5. **Minggu 2 — pahami logika SQL:** baca `docs/metabase-sql/` (terutama #44 Kelengkapan & #47 Warning) dan bandingkan dengan Metabase (`GET /api/card/<id>`) untuk memastikan backup masih sama; pertimbangkan mematikan `MB_FALLBACK_PROXY` (isi string kosong) karena `MB_API_KEY` sudah terisi.
6. Setiap fix: ikuti aturan `CHANGELOG_FIXES.md` & `handoffs/`, dan perbarui FSD/TSD (lihat `CLAUDE.md`/`AGENTS.md`).

## 11. Panduan platform (untuk penerus yang belum pernah memakainya)

Label menu di bawah mengikuti Metabase versi yang dipakai saat ini (komentar kode: v0.63) dan bisa sedikit
berbeda antar versi. Yang **pasti** benar adalah bagian yang menyebut path file — itu cara kode memakainya.

### 11.1 Metabase & "Question"

**Apa itu Metabase.** Aplikasi web untuk menjalankan query ke database lalu menampilkan hasilnya sebagai
tabel/grafik. Di PT Berau Coal tersedia di `https://metabase.beraucoal.co.id`. Project ini memakai Metabase
sebagai **satu-satunya jalan ke database** (tanpa VPN/SSH): dashboard dan Apps Script memanggil API Metabase,
bukan database langsung.

**Apa itu Question.** Satu query yang disimpan di Metabase, punya nomor (ID) dan nama. Ada dua jenis:
- *Question GUI* — dibuat dengan klik (pilih tabel, filter, group by).
- *Question native / SQL* — ditulis sebagai SQL. **Semua Question di project ini jenis SQL.**

Question SQL bisa punya **variabel** (disebut *template tag*), ditulis `{{nama}}` di dalam SQL, mis.
`{{start_date}}`. Saat Question dijalankan, nilainya diisi dari luar — dari kotak filter di Metabase, atau dari
parameter yang dikirim dashboard lewat API. Tiap template tag punya **ID internal** (UUID) yang dibuat
Metabase; ID inilah yang wajib ikut dikirim di setiap parameter (lihat `mbParams`, `fuel.html`).

**Question yang dipakai project ini**

| ID | Kunci di kode | Dipakai oleh | Template tag (parameter) |
|---|---|---|---|
| #40 | `get_fuel_filter_options` | `fuel.html` — isi dropdown filter | — (1 baris, kolom `result` berisi JSON `{sites, contractors, aktivitas, equipment_models, nomor_lambung}`) |
| #41 | `get_fuel_support_filtered` | `fuel.html` — Unit Support | site, contractor, aktivitas, equipment_model, nomor_lambung, start_date, end_date |
| #42 | `get_fuel_lv_filtered` | `fuel.html` — LV/Bus/Manhaul | sama dengan #41 |
| #43 | `get_fuel_ratio_filtered` | `fuel.html` — FR OB & Coal | sama dengan #41 |
| #44 | `get_fuel_completeness_filtered` | `fuel.html` — Kelengkapan Data | sama dengan #41 |
| #45 | `get_fuel_unit_filtered` | `fuel.html` — FR Per Unit | sama dengan #41 |
| #46 | `get_fuel_operator_filtered` | `fuel.html` — FR Per Operator | site, contractor, aktivitas, equipment_model, **operator**, start_date, end_date |
| #47 | `get_fuel_warnings_filtered` | `fuel.html` — Warning | sama dengan #41 |
| #48 | `get_operator_list` | `fuel.html` — dropdown operator | — (kolom `nama_operator`) |
| #49 | (`CONFIG.fuelQuestionId`) | `apps-script/sheet-autofill/Code.js` — fuel usage aktual harian | start_date, end_date |

Sumber: `MB_CARDS` di `fuel.html`, `CONFIG` di `sheet-autofill/Code.js`. Nama "kunci di kode" berasal dari nama
function Supabase lama.

**Lokasi di Metabase** (diverifikasi via API 2026-12-11): semua Question #40–#49 ada di collection
**"Fuel Monitoring Dashboard (API)"** (id 11, di root), database **"OLAP Datamart"** (id 10). Judulnya berpola
`Fuel Dashboard — <nama> (<kunci di kode>)`, mis. "Fuel Dashboard — Warning Temuan Data (get_fuel_warnings_filtered)";
#49 berjudul "Fuel Dashboard — Actual Fuel Usage Daily (Site x Contractor x Material)".
API key project terhubung ke user Metabase **"BIPC API Key"** (bukan superuser), anggota grup id 1 (grup bawaan
Metabase "All Users") dan grup id 7. Nama grup 7 hanya bisa dilihat admin.
Volume & distance OPTA **bukan** Question: Apps Script mengirim SQL ad-hoc ke `/api/dataset` (database 15) —
lihat `optaSql_` di `sheet-autofill/Code.js`.

**Konvensi wajib agar Question bisa dipanggil dashboard** (dari `mbParams` & `mbQuery`, `fuel.html`):
- Nama template tag harus persis seperti tabel di atas. Dashboard mengirim `p_site` → tag `site`, `p_start` → `start_date`, `p_end` → `end_date` (`MB_TAG_ALIAS`).
- Semua parameter dikirim bertipe teks (`type: 'category'`). Pilihan ganda dikirim **digabung koma**, mis. `"BMO1,LMO"` — SQL-nya harus memecah sendiri nilai itu.
- Parameter yang kosong **tidak dikirim sama sekali**, jadi filter opsional di SQL harus bisa dilewati (pola umum Metabase: klausa dibungkus `[[ AND … {{site}} … ]]`, atau tag diberi nilai default). Aktivitas wajib di #43/#45/#46 (dashboard mengirim `DEFAULT_AKTIVITAS` bila kosong); start_date juga wajib di #45/#46 (dashboard mengirim default tanggal).
- Hasil diambil lewat endpoint export `…/query/json` (tidak terpotong 2.000 baris seperti endpoint biasa). Nama kolom hasil diubah ke huruf kecil + `_` (`mbNormRow`).

**Cara melihat/mengecek Question di Metabase (UI)**
1. Login ke `https://metabase.beraucoal.co.id`.
2. Buka langsung `https://metabase.beraucoal.co.id/question/<ID>` (mis. `/question/47`), atau cari namanya lewat kotak pencarian. ID tampil di URL: `/question/47-nama-question`.
3. Klik ikon/tombol **Open editor** (atau "View the SQL") untuk melihat SQL-nya.
4. Isi kotak variabel di atas editor (site, tanggal, dst.), lalu **Run** (Ctrl+Enter) — hasilnya harus sama dengan yang tampil di dashboard untuk filter yang sama.
5. Sidebar **Variables** (ikon `{x}`) menampilkan tiap template tag: tipe, wajib/tidak, nilai default.

**Cara mengecek lewat API** (sama persis seperti dashboard; butuh API key — jangan tempel key ke chat/dokumen):
```bash
# Jalankan Question #49 untuk 1–2 Des 2026 (ID tag diambil dari CONFIG.fuelParamIds)
curl -s -X POST "https://metabase.beraucoal.co.id/api/card/49/query/json" \
  -H "x-api-key: $MB_API_KEY" \
  --data-urlencode 'parameters=[{"id":"<tag-id start_date>","type":"category","target":["variable",["template-tag","start_date"]],"value":"2026-12-01"},{"id":"<tag-id end_date>","type":"category","target":["variable",["template-tag","end_date"]],"value":"2026-12-02"}]' \
  --data-urlencode 'format_rows=false'

# Lihat definisi Question: SQL & ID template tag
curl -s "https://metabase.beraucoal.co.id/api/card/49" -H "x-api-key: $MB_API_KEY"
#   ID tag ada di dataset_query.stages[0]["template-tags"] (komentar MB_CARDS, fuel.html);
#   di versi Metabase lama: dataset_query.native["template-tags"].
```
Paling mudah: jalankan dashboard lokal (`serve.py`) dan lihat tab *Network* di DevTools browser — tiap request `/mb/api/card/<id>/query/json` menunjukkan parameter yang dikirim & respons Metabase.

**Cara membuat Question baru untuk dashboard**
1. Metabase → **+ New → SQL query** → pilih database (fuel equipment: "OLAP Datamart"; OPTA: "OLAP OPTA").
2. Tulis SQL dengan template tag `{{…}}` mengikuti konvensi di atas. Di sidebar Variables set tipe **Text**, atur wajib/default.
3. Uji dengan beberapa kombinasi filter (termasuk semua kosong) → **Save**, beri nama, simpan di collection yang bisa dibaca grup pemilik API key (bila tidak, API mengembalikan 403).
4. Catat ID dari URL, ambil ID template tag lewat `GET /api/card/<ID>`.
5. Daftarkan di `MB_CARDS` (`fuel.html`): `{ id: <ID>, uuid: '', tags: { site: '<uuid tag>', … } }`, lalu panggil `mbQuery('<kunci>', params)`.
6. Perbarui tabel Question di atas, FSD §3.5, dan simpan salinan SQL-nya ke repo (lihat §9).

**Mengubah SQL Question yang sudah dipakai (hati-hati)**
- Perubahan SQL **langsung live** begitu di-Save — tanpa deploy, berlaku untuk semua pemakai.
- Bila template tag dihapus lalu dibuat ulang (atau diganti nama), Metabase memberi **ID tag baru**. ID lama di `MB_CARDS`/`CONFIG.fuelParamIds` lalu diabaikan diam-diam → filter tidak berpengaruh (pernah terjadi pada #45, #46, #47 — lihat komentar di `MB_CARDS`). Setelah mengedit, selalu bandingkan ID tag via `GET /api/card/<ID>` dan perbarui kode bila berubah.
- Simpan SQL lama sebelum mengedit (Metabase menyimpan riwayat revisi, tapi salinan di repo lebih aman).

**Cara mengecek collection, judul, dan grup API key**
- *Collection & judul (UI):* buka `/question/<ID>` — judul tampil di atas, nama collection tampil sebagai breadcrumb/link di atas judul. Atau buka **Our analytics → Fuel Monitoring Dashboard (API)** untuk melihat semuanya sekaligus.
- *Collection & judul (API):* `GET /api/card/<ID>` → field `name` dan `collection.name`; `GET /api/collection/11` untuk detail collection.
- *Identitas API key:* `GET /api/user/current` dengan header `x-api-key` → `common_name` (nama user API key) dan `group_ids`.
- *Nama grup & izin collection (perlu admin, Pak Abi Nubli):* **Admin settings → People → Groups** (nama grup id 7 & anggotanya), **Admin settings → Authentication → API keys** (key mana terikat ke grup mana), **Admin settings → Permissions → Collections** (grup mana boleh membaca "Fuel Monitoring Dashboard (API)"). Non-admin mendapat 403 di `/api/permissions/group`.

**Mengapa SQL Question perlu disalin ke repo (backup)**
Seluruh logika FR per unit/operator, Kelengkapan Data, dan 5 jenis Warning hanya hidup di SQL Question #40–#49 —
dashboard cuma menampilkan hasilnya. Tanpa salinan: (1) bila Question terhapus, diedit keliru, atau Metabase
dimigrasi, logikanya hilang dan harus ditulis ulang dari nol; (2) perubahan SQL tidak tercatat di git, sehingga
saat angka dashboard berubah tidak bisa dilacak "apa yang diubah, kapan, oleh siapa"; (3) penerus tidak bisa
membaca aturan bisnis (mis. ambang Warning) tanpa akses Metabase.

**Backup ada di [`docs/metabase-sql/`](metabase-sql/)** (dibuat 2026-12-11 dari `GET /api/card/<id>`): satu file per
Question, `40_get_fuel_filter_options.sql` … `49_actual_fuel_usage_daily.sql`. Kepala tiap file mencatat judul,
collection, database, tanggal ubah terakhir di Metabase, dan **ID tiap template tag** — saat dibackup, semua ID tag
yang dipakai kode (`MB_CARDS`, `CONFIG.fuelParamIds`) cocok dengan Metabase. File ini **salinan**, bukan sumber:
mengubah file tidak mengubah Metabase. Setiap kali SQL di Metabase diubah, perbarui file-nya di commit yang sama
(dan cek ulang ID tag). Riwayat lama: `card47_warnings.sql` di arsip `Full Project/Daily Fuel Monitoring.zip`
(22 Sep 2026, identik dengan #47 kecuali komentar), dan `Full Project/Back Up Fuel Monitoring/` (SQL era Supabase).

**API key & public link**
- API key dibuat admin Metabase (Pak Abi Nubli) di **Admin settings → Authentication → API keys**, terikat ke satu grup. Grup itu harus punya akses ke collection tempat Question disimpan. Key dipasang di env `MB_API_KEY` (Vercel, lokal) dan Script Property `MB_API_KEY` (Apps Script) — lihat §5.
- Alternatif tanpa key: **Sharing → Public link** per Question, lalu UUID-nya diisi ke `uuid` di `MB_CARDS` (jalur `GET /api/public/card/<uuid>/query/json`). Saat ini semua `uuid` kosong → jalur API key yang dipakai.

**Membaca error di dashboard** (`mbErrorHint`, `fuel.html`)

| Gejala | Arti | Tindakan |
|---|---|---|
| 401 / 403 | API key salah/dicabut, atau grup key tak punya akses collection | Cek `MB_API_KEY`, minta admin cek izin collection |
| 404 | ID/UUID Question salah atau Question dihapus | Cek `MB_CARDS` vs Metabase |
| 400 | Parameter ditolak — nama/ID template tag tidak cocok | Ambil ulang ID tag via `GET /api/card/<ID>` |
| timeout (`57014`) | Query terlalu berat | Persempit tanggal; optimasi SQL |
| "Failed to fetch" | Halaman dibuka dari `file://` (CORS) | Buka lewat `serve.py` / Vercel |

### 11.2 Google Apps Script & clasp

- **Apps Script** = JavaScript yang berjalan di server Google, menempel ke sebuah Google Sheet (*bound script*). Dibuka dari sheet: **Extensions → Apps Script**. Kode project ini: `apps-script/sheet-autofill/Code.js`.
- **Script Properties** = penyimpanan key-value rahasia milik script (Project Settings → Script Properties). Dipakai untuk `MB_API_KEY` dan `LAST_SYNC`.
- **Dua project Apps Script yang berbeda** — jangan tertukar (diperiksa via `clasp clone` + `clasp list-deployments` 2026-12-11):

  | | Autofill — **dipakai** | Web App lama — **tidak dipakai** |
  |---|---|---|
  | Script ID | `17tNKZpY…` (`apps-script/sheet-autofill/.clasp.json`) | `1KaWIEEG…` |
  | Cara membuka | Google Sheet baru → **Extensions → Apps Script** (script terikat sheet) | `script.google.com/home/projects/1KaWIEEG…` (berdiri sendiri) |
  | Isi kode | Autofill dari Metabase; kode di Google **identik** dengan repo | `compile_fuel_data_v7`: hanya `doPost` penerima kiriman dari notebook `05_Fuel_Ratio_Sync_OPTA_Metabase.ipynb` + `doGet` dashboard; menulis/membaca sheet `.xlsx` lama `1BtX3fHG…`. Kode v7 hanya ada di Google (repo dulu menyimpan v6, sudah dihapus) |
  | Jadwal | Trigger `syncOtomatis` 07/12/17 | Tidak ada trigger |
  | Deployment Web App | Hanya @HEAD (tak dipakai) | @14 `AKfycbx2…` **masih hidup** (dulu cadangan dashboard), plus @2, @3, @HEAD |

  Cara membedakan dari luar: Web App lama tanpa parameter membalas `{"ok":false,"error":"Secret salah"}`, sedangkan `doGet` autofill membalas `{"ok":true,"info":"Pakai ?action=dashboard",…}`.
- **Menonaktifkan Web App:** buka project Apps Script-nya (script.google.com, login akun pemilik) → **Deploy → Manage deployments** → pilih deployment → **Archive**. URL-nya langsung berhenti; kode & sheet tidak terhapus.
- **Trigger** = jadwal otomatis. Lihat di editor Apps Script → ikon jam (**Triggers**): harus ada 3 baris `syncOtomatis` (time-driven). Trigger milik akun yang memasangnya. Log tiap eksekusi ada di menu **Executions**.
- **clasp** = CLI resmi Google untuk sinkron kode lokal ↔ Apps Script. Dari folder `apps-script/sheet-autofill/` (PowerShell): `clasp login` sekali, `clasp pull` untuk ambil versi terbaru, `clasp push` untuk mengirim. ID script ada di `.clasp.json`. `clasp push` langsung mengubah kode yang dipakai trigger.

### 11.3 Vercel

- Hosting dashboard. Tiap push ke `main` otomatis membuat deployment baru; tiap branch/PR mendapat **preview URL**.
- **CI/CD** (Continuous Integration / Continuous Deployment) = otomatisasi yang berjalan setiap kode di-push: CI menjalankan pemeriksaan (test, lint, build), CD men-deploy hasilnya. Di project ini **hanya ada CD**: integrasi GitHub → Vercel. Tidak ada CI (mis. GitHub Actions), jadi kode yang rusak tetap ter-deploy — uji lokal dulu sebelum push.
- File di `apps/fr-dashboard/api/*.js` otomatis menjadi endpoint serverless (`/api/sheet`, `/api/mb`); `vercel.json` mengatur rewrite `/mb/*`.
- Dashboard Vercel (akun akbarfadhilla, project `daily-fuel-monitoring`): **Deployments** (status & log build), **Logs** (log runtime function — tempat melihat error `/api/sheet`/`/api/mb`), **Settings → Environment Variables** (`MB_API_KEY` dkk.), **Settings → Domains**.

### 11.4 Google Sheet sebagai sumber data

- Dashboard membaca sheet lewat URL export CSV publik `https://docs.google.com/spreadsheets/d/<ID>/export?format=csv&gid=<gid>` (`api/sheet.js`). Syaratnya sharing **"Anyone with the link → Viewer"**.
- `gid` = ID tab, terlihat di URL saat tab dibuka (`…#gid=1118271256`). Mengganti nama tab tidak mengubah gid; menghapus lalu membuat ulang tab mengubahnya → perbarui `TABS` di `api/sheet.js`.
- Mengubah urutan kolom harian dapat mematahkan filter kolom G/I (`tabToRows`); menambah baris site–kontraktor baru diperlukan agar autofill bisa mengisinya.

## Catatan Konteks & Keputusan

<!-- Bagian ini diisi/diklarifikasi manual oleh user. Agen TIDAK BOLEH menimpa atau menghapus isinya; hanya boleh menambah. -->

- 2026-12-11 — Produksi: `https://fuel-monitoring-ten.vercel.app` (Vercel akun akbarfadhilla, project `daily-fuel-monitoring`).
- 2026-12-11 — `MB_API_KEY` sudah terisi di Vercel akbarfadhilla.
- 2026-12-11 — Sheet autofill & trigger dimiliki akun intern; API key Metabase diterbitkan admin Metabase (Pak Abi Nubli); Question Metabase dibuat akun intern.
- 2026-12-11 — `doGet` di `sheet-autofill` tidak di-deploy (CHANGELOG Fix #4/#5).
- 2026-12-11 — Trigger autofill otomatis: berjalan (dikonfirmasi user).
- 2026-12-11 — Web App lama & sheet lama tidak dipakai: `apps-script/fr-webapp-legacy/` dihapus, cadangan di `api/sheet.js` & `index.html` dibuang, `serve.py` meneruskan `/api/sheet` ke produksi. Mode demo dihapus dari `fuel.html`.
- 2026-12-11 — CI/CD: tidak ada selain integrasi GitHub → Vercel (auto-deploy saat push ke `main`). Tidak ada test/lint otomatis sebelum deploy.
- 2026-12-11 — User sempat khawatir Web App lama = Apps Script autofill yang kodenya diperbarui. Dicek: script ID berbeda, dan URL Web App lama masih menjalankan kode lama (lihat §11.2). Deployment-nya masih aktif → perlu di-Archive manual.
- 2026-12-11 — Backup SQL Question Metabase dibuat di `docs/metabase-sql/` atas permintaan user (sebelumnya hanya ada `card47_warnings.sql` di arsip zip luar repo).
- 2026-12-11 — Node.js di Vercel: 26.x (dikonfirmasi user).
- 2026-12-11 — User mengira project `1KaWIEEG…` adalah script yang dipakai. Hasil pemeriksaan: itu project Web App lama (penerima `doPost` dari notebook); yang mengisi sheet & dipakai dashboard adalah `17tNKZpY…` (terikat sheet). Lihat §11.2.
- 2026-12-11 — Lokasi Question & identitas API key diverifikasi via API (§11.1): collection "Fuel Monitoring Dashboard (API)", database "OLAP Datamart", user "BIPC API Key", grup id 1 & 7.

### PERLU KONFIRMASI

- PERLU KONFIRMASI: Apakah notebook `05_Fuel_Ratio_Sync_OPTA_Metabase.ipynb` masih dijalankan siapa pun (ia mengirim data ke Web App lama `1KaWIEEG…`)? Bila tidak → deployment Web App lama boleh di-Archive (§11.2). Per 2026-12-11 masih hidup.
- PERLU KONFIRMASI: Nama grup Metabase id 7 (tanya admin Metabase, Pak Abi Nubli — lihat §11.1).
