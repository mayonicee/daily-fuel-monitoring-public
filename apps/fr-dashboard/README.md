# Fuel Monitoring FR — PT Berau Coal

Dashboard FR Benchmark vs FR Aktual per Site-Kontraktor.

| Page | Isi | Sumber data |
|---|---|---|
| **Monthly** | KPI deviasi fuel + heatmap per site / kontraktor × bulan | Google Sheet autofill, tab `Monthly` |
| **Daily** | KPI + grafik FR / fuel usage harian | tab `OB` & `COAL` |
| **Per Unit** | Dashboard Metabase (`fuel.html`, tampilan asli) di dalam iframe | Metabase Question #40–#48 |

## Struktur

```
index.html          halaman utama (Monthly / Daily / Per Unit)
fuel.html           dashboard Per Unit (Metabase), dibuka dengan ?embed=1
assets/             logo & aset statis
api/sheet.js        Vercel function: baca Google Sheet lewat export CSV publik (+ cache CDN)
api/mb.js           Vercel function: proxy ke Metabase (dipakai fuel.html lewat /mb/...)
serve.py, run.bat   server lokal (http://localhost:8765) + proxy Metabase + /api/sheet -> produksi
vercel.json         rewrite /mb/* -> /api/mb dan /api/sheet
```

`index.html`, `fuel.html`, dan `api/` harus tetap di folder ini (root project Vercel) —
dipindah ke subfolder = routing & iframe Per Unit patah.

## Deploy ke Vercel

1. Import repo di Vercel: Framework preset **Other**, tanpa build command,
   **Root Directory = `apps/fr-dashboard`**.
2. Environment Variables:
   - `MB_API_KEY` — API key Metabase (wajib untuk page Per Unit).
   - `METABASE_URL` — opsional, default `https://metabase.beraucoal.co.id`.
   - `MB_FALLBACK_PROXY` — opsional; selama `MB_API_KEY` kosong, `/api/card/*` diteruskan ke
     `https://fuel-monitoring-dashboard.vercel.app/mb`. Isi string kosong untuk mematikan.
3. Deploy. Tiap push ke `main` akan otomatis di-deploy ulang.

## Jalankan lokal

```
run.bat            # atau: python serve.py
```

Isi `mb_api_key.txt` (tidak ikut di-commit) dengan API key Metabase untuk page Per Unit.
Secara lokal `serve.py` meneruskan `/api/sheet` ke `https://fuel-monitoring-ten.vercel.app/api/sheet`
(ubah lewat env `SHEET_API_URL`), jadi perubahan di `api/sheet.js` baru teruji setelah di-deploy (preview Vercel).
