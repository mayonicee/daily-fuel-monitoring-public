-- Metabase Question #47 — Fuel Dashboard — Warning Temuan Data (get_fuel_warnings_filtered)
-- Collection : Fuel Monitoring Dashboard (API) (id 11)
-- Database   : id 10 (OLAP Datamart)
-- Diubah terakhir di Metabase: 2026-09-22T06:53:15.24018Z
-- Dibackup dari GET /api/card/47 pada 2026-12-11. SALINAN BACKUP — sumber kebenaran tetap di Metabase;
-- bila SQL di Metabase diubah, perbarui file ini (lihat docs/TSD.md §11.1).
-- Template tags:
--   {{site}}  id=93a406db-3263-4ca6-935d-695221783805  type=text  required=False
--   {{contractor}}  id=06485deb-6919-40f1-9461-e6cb261f1f13  type=text  required=False
--   {{aktivitas}}  id=191d8974-125b-4972-a1ad-0f594241034d  type=text  required=False
--   {{equipment_model}}  id=53d47e22-f9d4-4ed0-8aa5-c4d88b473acd  type=text  required=False
--   {{nomor_lambung}}  id=3f7ecfa5-af9d-4234-9ac8-f1084d331915  type=text  required=False
--   {{start_date}}  id=7ab1f05b-cbd6-48c6-b754-47b66358b706  type=text  required=False
--   {{end_date}}  id=132b9045-61bb-417b-92f2-87a6e5673359  type=text  required=False
-- ============================================================================
-- Question #47 — Warning Temuan Data (get_fuel_warnings_filtered)
-- Diselaraskan dengan rules (2026-09-22):
-- 1) Unit Ganda = nomor_lambung + tanggal + shift (mitra/site hanya keterangan)
-- 2) HM/Odo 0: Awal=Akhir=0 ATAU delta=0, + pemakaian>0; Odo hanya Bus/LV/Manhaul
-- 3) Closing = Opening+Pengisian-Pemakaian > Capacity
-- 4) Fuel Burn: HM -> L/jam, Bus/LV/Manhaul -> L/km; > Baseline (tanpa +20%)
-- 5) Pengisian > Capacity DAN Jumlah Pengisian Fuel = 1x (>= 2x dianggap isi ulang wajar)
-- Hanya kombinasi contractor<->site yang sah (sama kelengkapan data):
--   BUMA:BMO1/LMO | FAD:LMO | KDC:BMO1 | MTL:BMO1 | MTN:SMO | PAMA:BMO2/GMO | BAR:BMO3
-- Semua checker di-dedupe 1 baris per (nomor_lambung, tanggal, shift).

WITH base AS (
  SELECT
    nomor_lambung,
    tanggal,
    CASE WHEN shift IS NULL THEN NULL WHEN shift = trunc(shift) THEN trunc(shift)::bigint::text ELSE shift::text END AS shift,
    contractor,
    site,
    equipment_type,
    "hm_awal_shift_(hr)"        AS hm_awal,
    "hm_akhir_shift_(hr)"       AS hm_akhir,
    "odometer_awal_shift_(km)"  AS odo_awal,
    "odometer_akhir_shift_(km)" AS odo_akhir,
    "pemakaian_fuel_(liter)"    AS pemakaian,
    "pengisian_fuel_(liter)"       AS pengisian,
    "jumlah_pengisian_fuel_(berapa_kali)" AS jumlah_pengisian,
    "opening_stock_fuel_tank_(liter)" AS opening_stock,
    "fuel_tank_capacity_(liter)"      AS capacity,
    "baseline_fuel_consumption_(liter/hour_atau_liter/km)" AS baseline_consumption
  FROM public.fuel_equipment f
  WHERE nomor_lambung IS NOT NULL
    AND (
      (lower(trim(contractor)) = 'buma' AND lower(replace(trim(site), ' ', '')) IN ('bmo1', 'lmo'))
      OR (lower(trim(contractor)) = 'fad'  AND lower(replace(trim(site), ' ', '')) IN ('lmo'))
      OR (lower(trim(contractor)) = 'kdc'  AND lower(replace(trim(site), ' ', '')) IN ('bmo1'))
      OR (lower(trim(contractor)) = 'mtl'  AND lower(replace(trim(site), ' ', '')) IN ('bmo1'))
      OR (lower(trim(contractor)) = 'mtn'  AND lower(replace(trim(site), ' ', '')) IN ('smo'))
      OR (lower(trim(contractor)) = 'pama' AND lower(replace(trim(site), ' ', '')) IN ('bmo2', 'gmo'))
      OR (lower(trim(contractor)) = 'bar'  AND lower(replace(trim(site), ' ', '')) IN ('bmo3'))
    )
    [[AND f.site = ANY(STRING_TO_ARRAY({{site}}, ','))]]
    [[AND f.contractor = ANY(STRING_TO_ARRAY({{contractor}}, ','))]]
    [[AND lower(f.aktivitas) = ANY(STRING_TO_ARRAY(lower({{aktivitas}}), ','))]]
    [[AND f.equipment_model = ANY(STRING_TO_ARRAY({{equipment_model}}, ','))]]
    [[AND f.nomor_lambung = ANY(STRING_TO_ARRAY({{nomor_lambung}}, ','))]]
    [[AND f.tanggal >= {{start_date}}]]
    [[AND f.tanggal <= {{end_date}}]]
),
dupes AS (
  SELECT
    nomor_lambung, tanggal, shift,
    STRING_AGG(DISTINCT contractor, '/' ORDER BY contractor) AS contractor,
    STRING_AGG(DISTINCT site, '/' ORDER BY site) AS site,
    MAX(CASE WHEN equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN NULL ELSE equipment_type END) AS equipment_type_hm,
    MAX(CASE WHEN equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN equipment_type ELSE NULL END) AS equipment_type_odo,
    COUNT(*) AS n
  FROM base
  GROUP BY nomor_lambung, tanggal, shift
  HAVING COUNT(*) > 1
),
row_issue AS (
  SELECT
    nomor_lambung, tanggal, shift, contractor, site, equipment_type, pemakaian,
    CASE
      WHEN equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN
        CASE
          WHEN COALESCE(odo_awal, 0) = 0 AND COALESCE(odo_akhir, 0) = 0 AND COALESCE(pemakaian, 0) > 0 THEN 'Odo = 0'
          WHEN COALESCE(odo_akhir, 0) - COALESCE(odo_awal, 0) = 0 AND COALESCE(pemakaian, 0) > 0 THEN 'Odo tetap (Awal=Akhir)'
          ELSE NULL
        END
      ELSE
        CASE
          WHEN COALESCE(hm_awal, 0) = 0 AND COALESCE(hm_akhir, 0) = 0 AND COALESCE(pemakaian, 0) > 0 THEN 'HM = 0'
          WHEN COALESCE(hm_akhir, 0) - COALESCE(hm_awal, 0) = 0 AND COALESCE(pemakaian, 0) > 0 THEN 'HM tetap (Awal=Akhir)'
          ELSE NULL
        END
    END AS issue
  FROM base
),
hm_odo_issues AS (
  SELECT
    nomor_lambung, tanggal, shift,
    STRING_AGG(DISTINCT contractor, '/' ORDER BY contractor) FILTER (WHERE issue IS NOT NULL) AS contractor,
    STRING_AGG(DISTINCT site, '/' ORDER BY site) FILTER (WHERE issue IS NOT NULL) AS site,
    MAX(CASE WHEN equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN NULL ELSE equipment_type END) FILTER (WHERE issue IS NOT NULL) AS equipment_type_hm,
    MAX(CASE WHEN equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN equipment_type ELSE NULL END) FILTER (WHERE issue IS NOT NULL) AS equipment_type_odo,
    COUNT(*) FILTER (WHERE issue IS NOT NULL) AS n_flagged,
    CASE
      WHEN bool_or(issue = 'HM = 0') THEN 'HM = 0'
      WHEN bool_or(issue = 'Odo = 0') THEN 'Odo = 0'
      ELSE MIN(issue) FILTER (WHERE issue IS NOT NULL)
    END AS issue,
    STRING_AGG(round(COALESCE(pemakaian, 0)::numeric, 1)::text, '/' ORDER BY pemakaian) FILTER (WHERE issue IS NOT NULL) AS pemakaian_list
  FROM row_issue
  GROUP BY nomor_lambung, tanggal, shift
  HAVING COUNT(*) FILTER (WHERE issue IS NOT NULL) > 0
),
stock_calc AS (
  SELECT
    nomor_lambung, tanggal, shift, contractor, site, equipment_type,
    COALESCE(opening_stock, 0) AS opening_stock,
    COALESCE(pengisian, 0) AS pengisian,
    COALESCE(pemakaian, 0) AS pemakaian,
    capacity,
    COALESCE(opening_stock, 0) + COALESCE(pengisian, 0) - COALESCE(pemakaian, 0) AS closing
  FROM base
  WHERE capacity > 0
),
stock_flagged AS (
  SELECT DISTINCT ON (nomor_lambung, tanggal, shift)
    nomor_lambung, tanggal, shift, contractor, site, equipment_type,
    opening_stock, pengisian, pemakaian, capacity, closing
  FROM stock_calc
  WHERE closing > capacity
  ORDER BY nomor_lambung, tanggal, shift, closing DESC
),
burn_calc AS (
  SELECT
    nomor_lambung, tanggal, shift, contractor, site, equipment_type,
    COALESCE(pemakaian, 0) AS pemakaian,
    CASE
      WHEN equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN (odo_akhir - odo_awal)
      ELSE (hm_akhir - hm_awal)
    END AS durasi,
    CASE
      WHEN equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN 'L/km'
      ELSE 'L/jam'
    END AS burn_unit,
    baseline_consumption,
    COALESCE(pemakaian, 0) / NULLIF(
      CASE
        WHEN equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN (odo_akhir - odo_awal)
        ELSE (hm_akhir - hm_awal)
      END, 0
    ) AS burn_rate
  FROM base
  WHERE baseline_consumption > 0
    AND (
      (equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') AND (odo_akhir - odo_awal) > 0)
      OR
      (equipment_type NOT IN ('Bus', 'Light Vehicle', 'Manhaul') AND (hm_akhir - hm_awal) > 0)
    )
),
burn_flagged AS (
  SELECT DISTINCT ON (nomor_lambung, tanggal, shift)
    nomor_lambung, tanggal, shift, contractor, site, equipment_type,
    pemakaian, durasi, burn_unit, baseline_consumption, burn_rate
  FROM burn_calc
  WHERE burn_rate > baseline_consumption
  ORDER BY nomor_lambung, tanggal, shift, burn_rate DESC
),
fill_calc AS (
  SELECT
    nomor_lambung, tanggal, shift, contractor, site, equipment_type,
    COALESCE(pengisian, 0) AS pengisian,
    capacity,
    COALESCE(NULLIF(jumlah_pengisian, 0), 1) AS jumlah_pengisian
  FROM base
  WHERE capacity > 0
),
fill_flagged AS (
  SELECT DISTINCT ON (nomor_lambung, tanggal, shift)
    nomor_lambung, tanggal, shift, contractor, site, equipment_type,
    pengisian, capacity, jumlah_pengisian
  FROM fill_calc
  WHERE pengisian > capacity
    AND jumlah_pengisian < 2
  ORDER BY nomor_lambung, tanggal, shift, pengisian DESC
)
SELECT
  'Unit Ganda'::text AS warning_type,
  d.nomor_lambung, d.tanggal, d.shift, d.contractor, d.site,
  d.equipment_type_hm, d.equipment_type_odo,
  NULL::numeric AS jumlah_pengisian,
  ('Duplikat ' || d.n || 'x (tgl & shift sama)')::text AS detail
FROM dupes d
UNION ALL
SELECT
  'HM/Odometer 0'::text AS warning_type,
  h.nomor_lambung, h.tanggal, h.shift, h.contractor, h.site,
  h.equipment_type_hm, h.equipment_type_odo,
  NULL::numeric AS jumlah_pengisian,
  (h.issue || ', Fuel ' || h.pemakaian_list || 'L'
    || CASE WHEN h.n_flagged > 1 THEN ' (duplikat ' || h.n_flagged || 'x)' ELSE '' END)::text AS detail
FROM hm_odo_issues h
UNION ALL
SELECT
  'Closing Stock'::text AS warning_type,
  s.nomor_lambung, s.tanggal, s.shift, s.contractor, s.site,
  CASE WHEN s.equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN NULL ELSE s.equipment_type END,
  CASE WHEN s.equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN s.equipment_type ELSE NULL END,
  NULL::numeric AS jumlah_pengisian,
  ('Closing ' || round(s.closing::numeric, 1) || 'L > Kapasitas ' || round(s.capacity::numeric, 1)
    || 'L (Opening ' || round(s.opening_stock::numeric, 1) || ' + Isi ' || round(s.pengisian::numeric, 1)
    || ' - Pakai ' || round(s.pemakaian::numeric, 1) || ')')::text AS detail
FROM stock_flagged s
UNION ALL
SELECT
  'Fuel Burn'::text AS warning_type,
  b.nomor_lambung, b.tanggal, b.shift, b.contractor, b.site,
  CASE WHEN b.equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN NULL ELSE b.equipment_type END,
  CASE WHEN b.equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN b.equipment_type ELSE NULL END,
  NULL::numeric AS jumlah_pengisian,
  ('Fuel Burn ' || round(b.burn_rate::numeric, 2) || ' ' || b.burn_unit
    || ' > Baseline ' || round(b.baseline_consumption::numeric, 2) || ' ' || b.burn_unit
    || ' (Fuel ' || round(b.pemakaian::numeric, 1) || 'L / ' || round(b.durasi::numeric, 1)
    || CASE WHEN b.burn_unit = 'L/km' THEN 'km)' ELSE 'jam)' END)::text AS detail
FROM burn_flagged b
UNION ALL
SELECT
  'Pengisian Fuel'::text AS warning_type,
  fl.nomor_lambung, fl.tanggal, fl.shift, fl.contractor, fl.site,
  CASE WHEN fl.equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN NULL ELSE fl.equipment_type END,
  CASE WHEN fl.equipment_type IN ('Bus', 'Light Vehicle', 'Manhaul') THEN fl.equipment_type ELSE NULL END,
  fl.jumlah_pengisian,
  ('Pengisian ' || round(fl.pengisian::numeric, 1) || 'L > Kapasitas ' || round(fl.capacity::numeric, 1)
    || 'L (1x pengisian)')::text AS detail
FROM fill_flagged fl
ORDER BY 3 DESC, 2;
