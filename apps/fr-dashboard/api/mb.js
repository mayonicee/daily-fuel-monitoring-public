// api/mb.js — proxy ke Metabase, pengganti serve.py untuk deploy di Vercel.
//
// Kenapa perlu: Metabase (OSS) tidak mengirim header CORS, jadi fuel.html yang di-serve
// dari domain Vercel tidak bisa memanggil METABASE_URL langsung dari browser. Serverless
// function ini menyajikan proxy yang sama di /mb/api/... -> {METABASE_URL}/api/...,
// pada origin yang sama, persis seperti serve.py di lingkungan lokal.
//
// Path target dikirim lewat query string (?path=...), BUKAN lewat file dinamis
// [...path].js — Vercel Functions tanpa framework Next.js hanya mendukung satu
// segmen dinamis per file, bukan catch-all multi-segmen, jadi rewrite di vercel.json
// yang mengoper :path* sebagai query string ini yang dipakai (lihat vercel.json).
//
// Isi env var MB_API_KEY di Vercel (Project Settings -> Environment Variables) dengan
// API key Metabase (Admin -> Settings -> Authentication -> API keys) untuk grup yang
// boleh melihat collection Question #40-#48. Tanpa MB_API_KEY, hanya Question dengan
// public link (uuid terisi di MB_CARDS pada fuel.html) yang bisa diakses.
//
// Cadangan: selama MB_API_KEY belum diisi di project Vercel ini, request diteruskan ke
// proxy /mb dashboard lama (MB_FALLBACK_PROXY, default fuel-monitoring-dashboard.vercel.app)
// yang sudah memasang API key — jadi page Per Unit tidak berhenti di 401 Unauthenticated.
// Isi MB_FALLBACK_PROXY dengan string kosong untuk mematikan cadangan ini.

export const config = { api: { bodyParser: false } };

const METABASE_URL = (process.env.METABASE_URL || 'https://metabase.beraucoal.co.id').replace(/\/$/, '');
const API_KEY = process.env.MB_API_KEY || '';
const FALLBACK_PROXY = (process.env.MB_FALLBACK_PROXY ?? 'https://fuel-monitoring-dashboard.vercel.app/mb').replace(/\/$/, '');

// Hanya endpoint ini yang boleh diteruskan — bukan proxy terbuka ke seluruh API Metabase.
const ALLOWED_PREFIXES = ['/api/public/card/', '/api/card/'];
const ALLOWED_SUFFIX = '/query/json';

async function readRawBody(req) {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  return Buffer.concat(chunks);
}

export default async function handler(req, res) {
  res.setHeader('Cache-Control', 'no-store');

  if (req.method !== 'GET' && req.method !== 'POST') {
    res.status(405).json({ error: 'method tidak diizinkan' });
    return;
  }

  const url = new URL(req.url, 'http://localhost');
  const targetPath = '/' + (url.searchParams.get('path') || '').replace(/^\/+/, '');
  url.searchParams.delete('path');
  const qs = url.searchParams.toString();

  const allowed = ALLOWED_PREFIXES.some((p) => targetPath.startsWith(p)) && targetPath.endsWith(ALLOWED_SUFFIX);
  if (!allowed) {
    res.status(403).json({ error: 'endpoint tidak diizinkan lewat proxy ini' });
    return;
  }

  const headers = { Accept: 'application/json' };
  const ctype = req.headers['content-type'];
  if (ctype) headers['Content-Type'] = ctype;
  if (API_KEY) headers['X-Api-Key'] = API_KEY;

  const body = req.method === 'POST' ? await readRawBody(req) : undefined;

  try {
    // Tanpa API key, jalur internal /api/card/:id pasti 401 -> lewat proxy lama yang punya key.
    const viaFallback = !API_KEY && FALLBACK_PROXY && targetPath.startsWith('/api/card/');
    const base = viaFallback ? FALLBACK_PROXY : METABASE_URL;
    const upstream = await fetch(base + targetPath + (qs ? '?' + qs : ''), {
      method: req.method,
      headers,
      body,
    });
    const data = Buffer.from(await upstream.arrayBuffer());
    res.status(upstream.status);
    res.setHeader('Content-Type', upstream.headers.get('content-type') || 'application/json');
    res.send(data);
  } catch (e) {
    res.status(502).json({ error: 'proxy gagal menghubungi Metabase: ' + String(e) });
  }
}
