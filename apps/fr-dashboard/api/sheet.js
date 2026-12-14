// api/sheet.js — data dashboard (tab Monthly, OB, COAL) untuk index.html
//
// Sumber UTAMA: Google Sheet "ver_02_Fuel Ratio Monitoring Berau Coal_Master Plus Binsua"
// (1CFGx_JM…), yang diisi otomatis dari Metabase oleh Apps Script terikat sheet
// (sheet-autofill/Code.js di folder Daily Fuel Monitoring). Sheet dibagikan "siapa pun
// yang punya link -> viewer", jadi dibaca lewat export CSV publik per tab — tanpa perlu
// men-deploy Web App Apps Script.
//
// Output:
//   { ok, updated, source, spreadsheet, sheets: { Monthly: [[...]], OB: [[...]], COAL: [[...]] } }
//   - tanggal -> 'yyyy-MM-dd', angka -> Number (pemisah ribuan & format akuntansi "(x)"
//     dibuang), teks lain apa adanya ('#DIV/0!', 'Hemat', ...)
//   - tab harian: hanya baris yang punya volume (kolom G) atau fuel (kolom I)
//
// Tidak ada sumber cadangan: bila export CSV gagal (mis. sheet tidak lagi dibagikan
// "siapa pun dengan link"), respons 502 dan dashboard menampilkan data terakhir di browser.
// (Cadangan Web App lama + sheet .xlsx lama dihapus 2026-12-11 atas keputusan user.)

export const config = { api: { bodyParser: false } };

const SPREADSHEET_ID = '1CFGx_JM-0jKo2b8ee0jpGgGBQAL9HKxVhGEu52U0PFc';
const TABS = [
  { key: 'Monthly', gid: '1995685421', daily: false },
  { key: 'OB', gid: '1118271256', daily: true },
  { key: 'COAL', gid: '1357791538', daily: true }
];

/** Parser CSV (RFC 4180: kutip ganda, "" di dalam kutip, newline di dalam kutip). */
export function parseCsv(text) {
  const rows = [];
  let row = [], cell = '', q = false;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (q) {
      if (ch === '"') {
        if (text[i + 1] === '"') { cell += '"'; i++; } else q = false;
      } else cell += ch;
    } else if (ch === '"') q = true;
    else if (ch === ',') { row.push(cell); cell = ''; }
    else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && text[i + 1] === '\n') i++;
      row.push(cell); rows.push(row); row = []; cell = '';
    } else cell += ch;
  }
  if (cell !== '' || row.length) { row.push(cell); rows.push(row); }
  return rows;
}

const NUM_RE = /^\(?-?[\d,]*\.?\d+\)?$/;

/** Satu sel teks tampilan -> nilai seperti Web App lama. */
export function convertCell(raw, isDateCol) {
  const v = String(raw).trim();
  if (v === '') return '';
  if (isDateCol) {
    let m = v.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/);  // M/D/YYYY (locale sheet: US)
    if (m) return `${m[3]}-${m[1].padStart(2, '0')}-${m[2].padStart(2, '0')}`;
    m = v.match(/^(\d{4})-(\d{2})-(\d{2})$/);
    if (m) return v;
  }
  if (v === '-') return 0;  // format akuntansi menampilkan 0 sebagai "-"
  if (NUM_RE.test(v) && /\d/.test(v)) {
    const neg = v.startsWith('(') && v.endsWith(')');
    const n = Number(v.replace(/[(),]/g, ''));
    if (Number.isFinite(n)) return Math.round((neg ? -n : n) * 1e6) / 1e6;
  }
  return v;
}

export function tabToRows(csvText, daily) {
  let rows = parseCsv(csvText).map((r, i) => r.map((c, j) => (i === 0 ? String(c).trim() : convertCell(c, daily && j === 0))));
  if (daily) rows = rows.filter((r, i) => i === 0 || (r[0] && (r[6] !== '' || r[8] !== '')));
  return rows;
}

async function fromSheetCsv() {
  const sheets = {};
  await Promise.all(TABS.map(async (t) => {
    const url = `https://docs.google.com/spreadsheets/d/${SPREADSHEET_ID}/export?format=csv&gid=${t.gid}`;
    const res = await fetch(url, { redirect: 'follow' });
    const type = res.headers.get('content-type') || '';
    if (!res.ok || !type.includes('text/csv')) throw new Error(`tab ${t.key}: HTTP ${res.status} ${type}`);
    sheets[t.key] = tabToRows(await res.text(), t.daily);
  }));
  return { ok: true, updated: new Date().toISOString(), source: 'google-sheet', spreadsheet: SPREADSHEET_ID, sheets };
}

export default async function handler(req, res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
  if (req.method === 'OPTIONS') { res.status(200).end(); return; }

  const fresh = String(req.url || '').includes('fresh');
  // CDN Vercel boleh menyimpan 60 detik; ?fresh=1 (tombol Refresh / auto-refresh) selalu baru
  res.setHeader('Cache-Control', fresh ? 'no-store' : 's-maxage=60, stale-while-revalidate=300');

  try {
    res.status(200).json(await fromSheetCsv());
  } catch (e) {
    res.setHeader('Cache-Control', 'no-store');
    res.status(502).json({ ok: false, error: 'gagal membaca Google Sheet: ' + String(e.message || e) });
  }
}
