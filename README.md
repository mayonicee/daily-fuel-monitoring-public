# Daily Fuel Monitoring — PT Berau Coal

Monitoring Fuel Ratio (FR) harian & bulanan per site-kontraktor: Google Sheet yang terisi
otomatis dari Metabase, plus dashboard web yang membacanya.

| | |
|---|---|
| **Tujuan** | Membandingkan FR Benchmark vs FR Aktual (Monthly / Daily / Per Unit) per site & kontraktor |
| **Stack** | Google Apps Script (clasp) · HTML/JS statis · Vercel Functions (Node) · Metabase API · Python (server lokal) |
| **Sumber data** | Metabase (Question #40–#49) + Google Sheet "Fuel Ratio Monitoring" |
| **Dokumentasi** | [FSD](docs/FSD.md) (fungsional) · [TSD](docs/TSD.md) (teknis) · [Serah terima](docs/handover.md) · [SQL Metabase](docs/metabase-sql) |
| **Status** | Aktif — dashboard di Vercel, autofill terjadwal 3×/hari |

## Alur data

```
Metabase (Question #49 fuel usage + replika OPTA db 15 volume/distance)
        │  Apps Script terikat sheet, jadwal 07:00 / 12:00 / 17:00 WITA
        ▼
Google Sheet "Fuel Ratio Monitoring" (tab Monthly, OB, Coal) — share: siapa saja dengan link
        │  export CSV publik
        ▼
apps/fr-dashboard  (Vercel)  → page Monthly / Daily / Per Unit
        └─ Per Unit (fuel.html) → /mb proxy → Metabase Question #40–#48
```

## Komponen

| Folder | Isi | Deploy ke | Status |
|---|---|---|---|
| [apps/fr-dashboard](apps/fr-dashboard) | Dashboard web (HTML statis + 2 Vercel function) | Vercel, Root Directory `apps/fr-dashboard` | Aktif |
| [apps-script/sheet-autofill](apps-script/sheet-autofill) | Autofill tab OB & Coal dari Metabase (Apps Script terikat sheet) | `clasp push` dari folder itu | Aktif |
| [docs](docs) | FSD (fungsional), TSD (teknis), serah terima | — | — |
| [CHANGELOG_FIXES.md](CHANGELOG_FIXES.md) | Riwayat perbaikan bug (terbaru di atas) | — | — |

## Mulai cepat

- **Dashboard lokal:** `apps/fr-dashboard/run.bat` (butuh Python 3.8+ dan `mb_api_key.txt`).
- **Ubah logika autofill:** edit `apps-script/sheet-autofill/Code.js`, lalu `clasp push`
  dari folder itu (jalankan clasp lewat PowerShell; path berspasi rusak di Git Bash).
- **Serah terima / pindah akun:** lihat [docs/handover.md](docs/handover.md).

## Rahasia (tidak pernah di-commit)

- `MB_API_KEY` Metabase: env var Vercel, Script Property di Apps Script, atau
  `apps/fr-dashboard/mb_api_key.txt` untuk lokal (di-ignore git).
