# Serah Terima — Daily Fuel Monitoring

Repo ini menggabungkan semua komponen (sebelumnya: repo `mayonicee/fuel-monitoring-fr` +
folder tanpa git). Riwayat commit dashboard ikut terbawa (`git log --follow apps/fr-dashboard/index.html`).

## Aset yang diserahkan

| Aset | ID / URL | Pemilik saat ini |
|---|---|---|
| Dashboard (prod) | https://fuel-monitoring-ten.vercel.app (`daily-fuel-monitoring.vercel.app` redirect 307 ke sini) | Vercel akbarfadhilla, project `daily-fuel-monitoring` ← repo `akbarfadhilla/daily-fuel-monitoring` |
| Google Sheet autofill | `1CFGx_JM-0jKo2b8ee0jpGgGBQAL9HKxVhGEu52U0PFc` (harus tetap "siapa saja dengan link: viewer") | akun Google pemilik sheet |
| Apps Script autofill | `17tNKZpYFU-Bb5Dsb0uXF6yqQzeI6w4ueTJwsu-Gj4nf3X6i4kZiln9qq` (terikat sheet di atas) | pemilik sheet |
| Apps Script Web App lama | `1KaWIEEGmqEG5fviCcAC8eKpu4glCfjUgmMuVLcw64i37DV4xtw_OZXWQ` — **tidak dipakai lagi sejak 2026-12-11** (kodenya dihapus dari repo; deployment-nya dinonaktifkan manual, lihat FSD) | akun Google lama |
| Dashboard lama Per Unit | https://fuel-monitoring-dashboard.vercel.app (repo `mayonicee/fuel-monitoring`, di luar repo ini) | mayonicee |
| Metabase | https://metabase.beraucoal.co.id — Question #40–#49, database 15 "OLAP OPTA" | admin Metabase |

## Memindahkan deploy Vercel ke repo baru

1. Di Vercel: **Add New → Project → Import** repo baru ini.
2. **Root Directory: `apps/fr-dashboard`**, Framework preset **Other**, tanpa build command.
3. Environment Variables: `MB_API_KEY` (wajib untuk Per Unit), `METABASE_URL` (opsional).
4. Deploy, lalu cek: halaman terbuka, page Monthly/Daily berisi data, page Per Unit memuat tabel,
   `https://<domain-baru>/api/sheet` mengembalikan JSON.
5. Bila ingin tetap memakai domain `fuel-monitoring-ten.vercel.app`: hapus domain itu dari project
   lama lalu tambahkan di project baru (Settings → Domains). Setelah itu project lama boleh
   diputus dari repo `mayonicee/fuel-monitoring-fr`.

> Jangan push struktur baru ini ke `mayonicee/fuel-monitoring-fr`: Vercel lama membaca repo itu
> tanpa Root Directory, jadi deploy-nya akan patah. Remote itu disimpan sebagai `legacy-mayonicee-fr`
> hanya untuk referensi.

## Ketergantungan yang perlu diketahui

- Selama `MB_API_KEY` belum diisi di Vercel, `api/mb.js` meneruskan request Per Unit ke
  `fuel-monitoring-dashboard.vercel.app/mb` (milik akun lama). Isi `MB_API_KEY` agar mandiri.
- `api/sheet.js` membaca sheet lewat export CSV publik, tanpa cadangan. Jika sheet dibuat
  privat, `/api/sheet` 502 dan dashboard hanya menampilkan data terakhir yang tersimpan di browser.
- Apps Script autofill: API key di Script Property `MB_API_KEY` (menu sheet "Fuel Sync" →
  "Atur API key Metabase"); jadwal otomatis dipasang lewat menu "Pasang jadwal otomatis".
  Trigger milik akun yang memasangnya — pasang ulang dari akun penerima.
