/**
 * Fuel Ratio Monitoring — autofill tab OB & Coal langsung dari Metabase
 * ============================================================================
 * Script ini menempel di spreadsheet (Extensions > Apps Script), tanpa VPN /
 * SSH / laptop. Sumber data (semuanya lewat Metabase, https):
 *   - Fuel usage aktual       : Question #49 (per tanggal, site, kontraktor, material)
 *   - Volume & distance aktual: replika OPTA di Metabase (database "OLAP OPTA", id 15)
 *       parameter 1 = Volume OB (Bcm)          -> "OB Actual"
 *       parameter 7 = Overburden Distance (Km) -> "OB Distance Actual"
 *       parameter 3 = Volume Coal Getting (Ton)-> "Coal Actual"
 *       parameter 8 = Coal Distance (Km)       -> "Coal Distance Actual"
 *     Replika menyimpan riwayat edit (detail_id sama muncul berkali-kali) ->
 *     ambil versi updated_at terakhir. Logika ini dicocokkan dengan view OPTA
 *     lama: 828 dari 832 nilai 1–26 Nov 2026 identik, 4 sisanya koreksi OPTA
 *     27 Nov yang belum sempat tersinkron.
 *
 * Aturan tulis (sama dengan Web App lama):
 *   - Hanya mengisi baris yang SUDAH ADA (Tanggal + Site + Kontraktor).
 *   - Nilai yang tidak ada di sumber dilewati -> isi sel lama tidak ditimpa.
 *   - Sel berisi formula tidak pernah ditimpa.
 *   - Baris ALL SITE dihitung ulang: fuel & volume = SUM,
 *     distance = rata-rata tertimbang volume.
 *
 * Pemakaian: menu "Fuel Sync" di spreadsheet. Jadwal otomatis dipasang lewat
 * menu "Pasang jadwal otomatis" (07:00, 12:00, 17:00 WITA).
 * API key Metabase disimpan di Script Properties (MB_API_KEY), bukan di kode.
 * ============================================================================
 */

const CONFIG = {
  metabaseUrl: 'https://metabase.beraucoal.co.id',
  fuelQuestionId: 49,
  fuelParamIds: {
    start_date: 'dea5b843-7b3a-4e5c-b7c8-879cb21f030a',
    end_date: '771d68df-3e6b-4e8c-9c44-3625e9ca3687'
  },
  optaDatabaseId: 15,
  lookbackDays: 7,          // selalu sync ulang 7 hari terakhir (juga lintas bulan)
  triggerHours: [7, 12, 17],
  maxDaysPerOptaQuery: 150, // /api/dataset dibatasi 2000 baris; 150 hari x ~10 baris aman
  // Distance di atas ini hampir pasti salah satuan (meter) di OPTA -> dilaporkan.
  // Maks. wajar Jan–Nov 2026: OB 18,4 km, Coal 33,2 km.
  maxDistanceKm: { OB: 25, Coal: 60 }
};

const TABS = { OB: 'OB', Coal: 'Coal' };
const HEADER_SCAN_ROWS = 10;

// ================================ MENU =====================================

function onOpen() {
  SpreadsheetApp.getUi().createMenu('Fuel Sync')
    .addItem('Sync sekarang (awal bulan / 7 hari terakhir s/d kemarin)', 'menuSyncAuto')
    .addItem('Sync rentang tanggal…', 'menuSyncRange')
    .addSeparator()
    .addItem('Pasang jadwal otomatis (07:00, 12:00, 17:00)', 'menuInstallTriggers')
    .addItem('Hapus jadwal otomatis', 'menuRemoveTriggers')
    .addItem('Atur API key Metabase', 'menuSetApiKey')
    .addItem('Lihat hasil sync terakhir', 'menuLastResult')
    .addToUi();
}

function menuSyncAuto() {
  ensureApiKey_();
  const { from, to } = autoRange_();
  showResult_(syncRange(from, to));
}

function menuSyncRange() {
  ensureApiKey_();
  const ui = SpreadsheetApp.getUi();
  const res = ui.prompt('Sync rentang tanggal', 'Format: YYYY-MM-DD YYYY-MM-DD (mis. 2026-11-01 2026-11-30)', ui.ButtonSet.OK_CANCEL);
  if (res.getSelectedButton() !== ui.Button.OK) return;
  const [from, to] = res.getResponseText().trim().split(/\s+/);
  if (!isYmd_(from) || !isYmd_(to || from) || from > (to || from)) {
    ui.alert('Format tanggal salah. Contoh: 2026-11-01 2026-11-30');
    return;
  }
  showResult_(syncRange(from, to || from));
}

function menuInstallTriggers() {
  ensureApiKey_();
  removeTriggers_();
  CONFIG.triggerHours.forEach(h =>
    ScriptApp.newTrigger('syncOtomatis').timeBased().atHour(h).nearMinute(0).everyDays(1)
      .inTimezone(Session.getScriptTimeZone()).create());
  SpreadsheetApp.getUi().alert(`Jadwal terpasang: setiap hari jam ${CONFIG.triggerHours.join(', ')} (${Session.getScriptTimeZone()}).\n` +
    'Google menjalankannya dalam rentang ±15 menit dari jam tersebut.');
}

function menuRemoveTriggers() {
  const n = removeTriggers_();
  SpreadsheetApp.getUi().alert(`${n} jadwal dihapus.`);
}

function menuSetApiKey() {
  const ui = SpreadsheetApp.getUi();
  const res = ui.prompt('API key Metabase', 'Tempel MB_API_KEY (diawali "mb_"):', ui.ButtonSet.OK_CANCEL);
  if (res.getSelectedButton() !== ui.Button.OK) return;
  const key = res.getResponseText().trim();
  if (!key) return;
  PropertiesService.getScriptProperties().setProperty('MB_API_KEY', key);
  ui.alert('API key tersimpan di Script Properties.');
}

function menuLastResult() {
  const last = PropertiesService.getScriptProperties().getProperty('LAST_SYNC');
  SpreadsheetApp.getUi().alert(last ? formatResult_(JSON.parse(last)) : 'Belum pernah sync.');
}

/** Dipanggil oleh trigger waktu. */
function syncOtomatis() {
  const { from, to } = autoRange_();
  syncRange(from, to);
}

// ================================ SYNC =====================================

/**
 * Sync satu rentang tanggal (YYYY-MM-DD, inklusif). Mengembalikan ringkasan
 * dan menyimpannya di Script Property LAST_SYNC.
 */
function syncRange(from, to) {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(30 * 1000)) throw new Error('Sync lain sedang berjalan, coba lagi sebentar.');
  const result = { at: new Date().toISOString(), from, to, written: 0, unchanged: 0, notFound: [], errors: [] };
  try {
    let opta = [], fuel = [];
    try { opta = fetchOpta_(from, to); } catch (err) { result.errors.push('OPTA (Metabase): ' + err.message); }
    try { fuel = fetchFuel_(from, to); } catch (err) { result.errors.push('Fuel (Metabase #49): ' + err.message); }
    result.optaRows = opta.length;
    result.fuelRows = fuel.length;

    const rows = combine_(opta, fuel);
    // Distance > batas wajar = kemungkinan diinput dalam meter di OPTA. Tetap ditulis
    // apa adanya (sumber = OPTA), tapi dilaporkan agar dikoreksi di OPTA.
    result.warnings = rows
      .filter(r => r.actual_distance > CONFIG.maxDistanceKm[r.material])
      .map(r => `${r.tanggal} ${r.site} ${r.contractor} ${r.material} distance=${r.actual_distance}`);
    const ss = SpreadsheetApp.getActiveSpreadsheet();
    const sheets = {};
    rows.forEach(row => {
      const s = sheets[row.material] = sheets[row.material] || loadSheet_(ss, TABS[row.material]);
      const i = s.index[[row.tanggal, row.site, row.contractor].join('|')];
      if (i === undefined) { result.notFound.push(`${row.tanggal} | ${row.site} | ${row.contractor} | ${row.material}`); return; }
      [[s.volCol, row.actual_volume], [s.distCol, row.actual_distance], [s.fuelCol, row.actual_fuel_usage]]
        .forEach(([c, v]) => {
          const r = setCell_(s, i, c, v);
          if (r === 'written') { result.written++; s.touched.add(row.tanggal); }
          else if (r === 'same') result.unchanged++;
        });
    });

    Object.values(sheets).forEach(s => {
      s.touched.forEach(d => updateAllSiteRow_(s, d));
      flush_(s);
    });
    SpreadsheetApp.flush();
    if (result.written) CacheService.getScriptCache().remove('dashboard:n');  // dashboard langsung baca data baru
  } catch (err) {
    result.errors.push(err.message);
  } finally {
    lock.releaseLock();
    const stored = Object.assign({}, result, { notFound: result.notFound.slice(0, 40), notFoundCount: result.notFound.length });
    PropertiesService.getScriptProperties().setProperty('LAST_SYNC', JSON.stringify(stored));
    console.log(formatResult_(stored));
  }
  if (result.errors.length && !result.written) throw new Error(result.errors.join(' | '));
  return result;
}

// ============================== METABASE ===================================

function apiKey_() {
  const key = PropertiesService.getScriptProperties().getProperty('MB_API_KEY');
  if (!key) throw new Error('API key Metabase belum diatur. Menu Fuel Sync > Atur API key Metabase.');
  return key;
}

function ensureApiKey_() {
  if (!PropertiesService.getScriptProperties().getProperty('MB_API_KEY')) menuSetApiKey();
  apiKey_();
}

function mbFetch_(path, options) {
  const res = UrlFetchApp.fetch(CONFIG.metabaseUrl + path, Object.assign({
    method: 'post', muteHttpExceptions: true, headers: { 'x-api-key': apiKey_() }
  }, options));
  const code = res.getResponseCode(), text = res.getContentText();
  if (code >= 300) throw new Error(`HTTP ${code}: ${text.slice(0, 200)}`);
  return JSON.parse(text);
}

/** Fuel usage: [{ tanggal, site, contractor, material, actual_fuel_usage_liter }] */
function fetchFuel_(from, to) {
  const p = (name, value) => ({ id: CONFIG.fuelParamIds[name], type: 'category', target: ['variable', ['template-tag', name]], value });
  const rows = mbFetch_(`/api/card/${CONFIG.fuelQuestionId}/query/json`, {
    payload: { parameters: JSON.stringify([p('start_date', from), p('end_date', to)]), format_rows: 'false' }
  });
  if (!Array.isArray(rows)) throw new Error('Respons tidak terduga: ' + JSON.stringify(rows).slice(0, 200));
  return rows;
}

/** Volume & distance OPTA: [{ tgl, site, kontraktor, ob_vol, ob_dist, coal_vol, coal_dist }] */
function fetchOpta_(from, to) {
  const out = [];
  let start = from;
  while (start <= to) {
    const endD = parseYmd_(start);
    endD.setDate(endD.getDate() + CONFIG.maxDaysPerOptaQuery - 1);
    const end = ymd_(endD) < to ? ymd_(endD) : to;
    const res = mbFetch_('/api/dataset', {
      contentType: 'application/json',
      payload: JSON.stringify({ database: CONFIG.optaDatabaseId, type: 'native', native: { query: optaSql_(start, end) } })
    });
    if (res.error || !res.data) throw new Error(res.error || 'respons tanpa data');
    const cols = res.data.cols.map(c => c.name);
    res.data.rows.forEach(r => out.push(Object.fromEntries(cols.map((c, j) => [c, r[j]]))));
    const next = parseYmd_(end);
    next.setDate(next.getDate() + 1);
    start = ymd_(next);
  }
  return out;
}

function optaSql_(from, to) {
  if (!isYmd_(from) || !isYmd_(to)) throw new Error('Tanggal tidak valid');
  return `
with h as (
  select distinct on (transaction_id) transaction_id, periode, site_id, company_id, type_id
  from optadb_live.transaction_data_actual
  where periode between '${from}' and '${to}'
  order by transaction_id, updated_at desc
), d as (
  select distinct on (detail_id) detail_id, transaction_id, parameter_id, nilai
  from optadb_live.transaction_detail_data_actual
  where parameter_id in (1, 3, 7, 8) and transaction_id in (select transaction_id from h)
  order by detail_id, updated_at desc
)
select to_char(h.periode, 'YYYY-MM-DD') as tgl, s.name as site, c.name as kontraktor,
  max(case when d.parameter_id = 1 then d.nilai end) as ob_vol,
  max(case when d.parameter_id = 7 then d.nilai end) as ob_dist,
  max(case when d.parameter_id = 3 then d.nilai end) as coal_vol,
  max(case when d.parameter_id = 8 then d.nilai end) as coal_dist
from d
join h on h.transaction_id = d.transaction_id
join optadb_live.opta_m_sites s on s.id = h.site_id
join optadb_live.opta_m_contractors c on c.id = h.company_id
where h.type_id = 1
group by 1, 2, 3
order by 1, 2, 3`;
}

// =============================== GABUNG ====================================

/** "BMO 1" (OPTA) dan "BMO1" (sheet/Metabase) disamakan: tanpa spasi, huruf besar. */
const normSite_ = v => String(v).replace(/\s+/g, '').toUpperCase();
const normText_ = v => String(v).trim().toUpperCase();

function combine_(opta, fuel) {
  const rows = {};
  const put = (tgl, site, contractor, material, field, value) => {
    if (value === null || value === undefined || value === '') return;
    const t = String(tgl).slice(0, 10), st = normSite_(site), ct = normText_(contractor);
    const k = [t, st, ct, material].join('|');
    rows[k] = rows[k] || { tanggal: t, site: st, contractor: ct, material,
                           actual_volume: null, actual_distance: null, actual_fuel_usage: null };
    rows[k][field] = Number(value);
  };
  opta.forEach(r => {
    put(r.tgl, r.site, r.kontraktor, 'OB', 'actual_volume', r.ob_vol);
    put(r.tgl, r.site, r.kontraktor, 'OB', 'actual_distance', r.ob_dist);
    put(r.tgl, r.site, r.kontraktor, 'Coal', 'actual_volume', r.coal_vol);
    put(r.tgl, r.site, r.kontraktor, 'Coal', 'actual_distance', r.coal_dist);
  });
  fuel.forEach(r => {
    const m = String(r.material).trim().toLowerCase();
    const material = m === 'ob' ? 'OB' : m === 'coal' ? 'Coal' : null;  // material lain tak punya tab
    if (material) put(r.tanggal, r.site, r.contractor, material, 'actual_fuel_usage', r.actual_fuel_usage_liter);
  });
  return Object.values(rows);
}

// ================================ SHEET ====================================

function loadSheet_(ss, name) {
  const target = name.trim().toLowerCase();
  const sheet = ss.getSheets().find(s => s.getName().trim().toLowerCase() === target);
  if (!sheet) throw new Error(`Tab "${name}" tidak ditemukan.`);
  const range = sheet.getDataRange();
  const data = range.getValues();
  const formulas = range.getFormulas();

  let headerRow = -1;
  for (let r = 0; r < Math.min(HEADER_SCAN_ROWS, data.length) && headerRow < 0; r++) {
    if (data[r].some(v => /fuel/i.test(v) && /actual/i.test(v))) headerRow = r;
  }
  if (headerRow < 0) throw new Error(`Header "Fuel ... Actual" tidak ditemukan di tab "${name}".`);
  const h = data[headerRow].map(v => String(v).trim().toLowerCase());
  const fuelCol = h.findIndex(v => v.includes('fuel') && v.includes('actual'));
  const volCol = h.findIndex(v => v.endsWith(' actual') && !v.includes('fuel') && !v.includes('distance') && !v.includes(' fr '));
  const distCol = h.findIndex(v => v.includes('distance') && v.includes('actual'));

  const index = {};
  for (let i = headerRow + 1; i < data.length; i++) {
    const key = [dateKey_(data[i][0]), normSite_(data[i][1]), normText_(data[i][2])].join('|');
    if (!(key in index)) index[key] = i;
  }
  return { sheet, data, formulas, headerRow, fuelCol, volCol, distCol, index, dirty: {}, touched: new Set() };
}

/** 'written' | 'same' | 'skip'. Perubahan ditampung dulu, ditulis sekaligus di flush_(). */
function setCell_(s, i, c, value) {
  if (c < 0 || value === null || value === undefined || !isFinite(value)) return 'skip';
  if (s.formulas[i][c]) return 'skip';
  const old = s.data[i][c];
  if (old !== '' && old !== null && Math.abs(Number(old) - value) < 1e-9) return 'same';
  s.data[i][c] = value;
  (s.dirty[c] = s.dirty[c] || new Set()).add(i);
  return 'written';
}

/** Tulis sel yang berubah per kolom, dikelompokkan per blok baris berurutan. */
function flush_(s) {
  Object.keys(s.dirty).forEach(key => {
    const c = Number(key);
    const rowsIdx = [...s.dirty[c]].sort((a, b) => a - b);
    let start = 0;
    for (let k = 1; k <= rowsIdx.length; k++) {
      if (k === rowsIdx.length || rowsIdx[k] !== rowsIdx[k - 1] + 1) {
        const block = rowsIdx.slice(start, k);
        s.sheet.getRange(block[0] + 1, c + 1, block.length, 1).setValues(block.map(i => [s.data[i][c]]));
        start = k;
      }
    }
  });
  s.dirty = {};
}

/** Baris ALL SITE: fuel & volume = SUM, distance = rata-rata tertimbang volume. */
function updateAllSiteRow_(s, date) {
  let sumFuel = 0, sumVol = 0, sumVolDist = 0, hasVol = false, allRow = -1;
  const num = v => Number(v) || 0;
  for (let i = s.headerRow + 1; i < s.data.length; i++) {
    if (dateKey_(s.data[i][0]) !== date) continue;
    if (normSite_(s.data[i][1]) === 'ALLSITE') { allRow = i; continue; }
    sumFuel += num(s.data[i][s.fuelCol]);
    if (s.volCol >= 0 && s.data[i][s.volCol] !== '') {
      hasVol = true;
      sumVol += num(s.data[i][s.volCol]);
      if (s.distCol >= 0) sumVolDist += num(s.data[i][s.volCol]) * num(s.data[i][s.distCol]);
    }
  }
  if (allRow < 0) return;
  setCell_(s, allRow, s.fuelCol, sumFuel);
  if (!hasVol) return;
  setCell_(s, allRow, s.volCol, sumVol);
  setCell_(s, allRow, s.distCol, sumVol ? sumVolDist / sumVol : 0);
}

// ============================ WEB APP DASHBOARD ============================
// Dibaca oleh dashboard https://fuel-monitoring-ten.vercel.app (fr-dashboard/api/sheet.js).
// Format output SAMA dengan Web App lama (fr-dashboard/apps-script/Code.js):
//   { ok, updated, sheets: { Monthly: [[...]], OB: [[...]], COAL: [[...]] } }

const SPREADSHEET_ID = '1CFGx_JM-0jKo2b8ee0jpGgGBQAL9HKxVhGEu52U0PFc';
const DASHBOARD_TABS = ['Monthly', 'OB', 'COAL'];
const DASHBOARD_CACHE_SEC = 120;

function doGet(e) {
  const p = (e && e.parameter) || {};
  try {
    if (p.action !== 'dashboard') return json_({ ok: true, info: 'Pakai ?action=dashboard', last_sync: lastSync_() });
    const cache = CacheService.getScriptCache();
    const n = Number(cache.get('dashboard:n'));
    if (p.fresh !== '1' && n) {
      const keys = Array.from({ length: n }, (_, i) => 'dashboard:' + i);
      const parts = cache.getAll(keys);
      if (keys.every(k => parts[k] != null)) {
        return ContentService.createTextOutput(keys.map(k => parts[k]).join('')).setMimeType(ContentService.MimeType.JSON);
      }
    }
    const text = JSON.stringify(dashboardData_());
    const chunks = {};  // CacheService: maks 100 KB per key
    for (let i = 0; i * 90000 < text.length; i++) chunks['dashboard:' + i] = text.slice(i * 90000, (i + 1) * 90000);
    chunks['dashboard:n'] = String(Object.keys(chunks).length);
    try { cache.putAll(chunks, DASHBOARD_CACHE_SEC); } catch (err) { /* cache opsional */ }
    return ContentService.createTextOutput(text).setMimeType(ContentService.MimeType.JSON);
  } catch (err) {
    return json_({ ok: false, error: err.message });
  }
}

function dashboardData_() {
  const ss = SpreadsheetApp.getActiveSpreadsheet() || SpreadsheetApp.openById(SPREADSHEET_ID);
  const tz = Session.getScriptTimeZone();
  const out = { ok: true, updated: new Date().toISOString(), source: 'sheet-autofill', last_sync: lastSync_(), sheets: {} };
  DASHBOARD_TABS.forEach(name => {
    try {
      const sheet = ss.getSheets().find(s => s.getName().trim().toLowerCase() === name.toLowerCase());
      if (!sheet) throw new Error(`Tab "${name}" tidak ditemukan`);
      const range = sheet.getDataRange();
      const values = range.getValues(), display = range.getDisplayValues();
      // Tanggal -> yyyy-MM-dd, angka dibulatkan 6 desimal, sisanya teks tampilan
      let rows = values.map((row, r) => row.map((v, c) => {
        if (v instanceof Date) return Utilities.formatDate(v, tz, 'yyyy-MM-dd');
        if (typeof v === 'number') return Math.round(v * 1e6) / 1e6;
        return display[r][c];
      }));
      // Tab harian: buang tanggal yang belum punya volume / fuel aktual (kolom G & I)
      if (name !== 'Monthly') rows = rows.filter((r, i) => i === 0 || (r[0] && (r[6] !== '' || r[8] !== '')));
      out.sheets[name] = rows;
    } catch (err) {
      out.sheets[name] = { error: err.message };
    }
  });
  return out;
}

function lastSync_() {
  const v = PropertiesService.getScriptProperties().getProperty('LAST_SYNC');
  if (!v) return null;
  const r = JSON.parse(v);
  return { at: r.at, from: r.from, to: r.to, written: r.written, errors: r.errors };
}

function json_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(ContentService.MimeType.JSON);
}

// =============================== TANGGAL ===================================

const isYmd_ = v => /^\d{4}-\d{2}-\d{2}$/.test(String(v));
const ymd_ = d => Utilities.formatDate(d, Session.getScriptTimeZone(), 'yyyy-MM-dd');
const parseYmd_ = v => { const [y, m, d] = v.split('-').map(Number); return new Date(y, m - 1, d, 12); };

function dateKey_(v) {
  if (v instanceof Date) return ymd_(v);
  const p = String(v).trim().split('/');
  if (p.length === 3) {
    const [m, d, y] = p.map(Number);
    if (y && m && d) return ymd_(new Date(y, m - 1, d, 12));
  }
  return String(v).trim().slice(0, 10);
}

/**
 * Rentang otomatis: awal bulan ini (atau bulan lalu bila hari ini tgl 1)
 * s/d kemarin, dan selalu mencakup lookbackDays hari terakhir.
 */
function autoRange_() {
  const today = parseYmd_(ymd_(new Date()));
  const yesterday = new Date(today); yesterday.setDate(today.getDate() - 1);
  const first = new Date(yesterday.getFullYear(), yesterday.getMonth(), 1, 12);  // awal bulan dari "kemarin"
  const lookback = new Date(yesterday); lookback.setDate(yesterday.getDate() - (CONFIG.lookbackDays - 1));
  return { from: ymd_(lookback < first ? lookback : first), to: ymd_(yesterday) };
}

// ================================ UTIL =====================================

function removeTriggers_() {
  const ts = ScriptApp.getProjectTriggers().filter(t => t.getHandlerFunction() === 'syncOtomatis');
  ts.forEach(t => ScriptApp.deleteTrigger(t));
  return ts.length;
}

function formatResult_(r) {
  const lines = [
    `Sync ${r.from} s/d ${r.to}  (${new Date(r.at).toLocaleString('id-ID')})`,
    `Data OPTA: ${r.optaRows ?? '-'} baris · Fuel: ${r.fuelRows ?? '-'} baris`,
    `Sel diperbarui: ${r.written} · sudah sama: ${r.unchanged}`
  ];
  const nf = r.notFoundCount ?? (r.notFound || []).length;
  if (nf) lines.push(`${nf} baris sumber tidak ada di sheet, mis.: ${(r.notFound || []).slice(0, 4).join('; ')}`);
  if (r.warnings && r.warnings.length) lines.push(`PERIKSA di OPTA — distance tidak wajar (kemungkinan meter):\n  ${r.warnings.join('\n  ')}`);
  if (r.errors && r.errors.length) lines.push('GAGAL: ' + r.errors.join(' | '));
  return lines.join('\n');
}

function showResult_(r) {
  SpreadsheetApp.getUi().alert(formatResult_(Object.assign({ notFoundCount: r.notFound.length }, r)));
}
