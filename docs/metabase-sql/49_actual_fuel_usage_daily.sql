-- Metabase Question #49 — Fuel Dashboard — Actual Fuel Usage Daily (Site x Contractor x Material)
-- Collection : Fuel Monitoring Dashboard (API) (id 11)
-- Database   : id 10 (OLAP Datamart)
-- Diubah terakhir di Metabase: 2026-10-02T02:46:09.561478Z
-- Dibackup dari GET /api/card/49 pada 2026-12-11. SALINAN BACKUP — sumber kebenaran tetap di Metabase;
-- bila SQL di Metabase diubah, perbarui file ini (lihat docs/TSD.md §11.1).
-- Template tags:
--   {{start_date}}  id=dea5b843-7b3a-4e5c-b7c8-879cb21f030a  type=text  required=False
--   {{end_date}}  id=771d68df-3e6b-4e8c-9c44-3625e9ca3687  type=text  required=False
--   {{site}}  id=cd4ff07d-7968-458f-b26f-98a7b0c0ccf7  type=text  required=False
--   {{contractor}}  id=a24c2e39-b927-465f-a0bb-641a75f1f313  type=text  required=False
-- ============================================================================
-- Fuel Dashboard (Kontraktual vs Aktual) — Actual Fuel Usage harian
-- Grain: 1 baris per tanggal + site + contractor + material (OB/Coal/Others)
-- "Actual Fuel Usage" = SUM(verified_pengisian_fuel) — kolom numerik hasil
-- verifikasi (bukan raw pengisian_fuel_(liter)), konsisten dengan Question
-- #45/#46 (Fuel Ratio per Unit/Operator).
-- Hanya kombinasi contractor+site yang valid (sama seperti Kelengkapan Data/
-- Warning/#45/#46): BUMA:BMO1/LMO, FAD:LMO, KDC:BMO1, MTL:BMO1, MTN:SMO,
-- PAMA:BMO2/GMO, BAR:BMO3.
-- Quarterly & Monthly tinggal GROUP BY date_trunc dari hasil ini — tidak perlu
-- Question terpisah untuk tiap granularitas.
SELECT
  f.tanggal,
  f.site,
  f.contractor,
  CASE WHEN f."ob_/_coal_category" IN ('OB', 'Coal') THEN f."ob_/_coal_category" ELSE 'Others' END AS material,
  SUM(f.verified_pengisian_fuel)::numeric AS actual_fuel_usage_liter
FROM public.fuel_equipment f
WHERE f.tanggal IS NOT NULL
  AND (
    (lower(trim(f.contractor)) = 'buma' AND lower(replace(trim(f.site), ' ', '')) IN ('bmo1', 'lmo'))
    OR (lower(trim(f.contractor)) = 'fad'  AND lower(replace(trim(f.site), ' ', '')) IN ('lmo'))
    OR (lower(trim(f.contractor)) = 'kdc'  AND lower(replace(trim(f.site), ' ', '')) IN ('bmo1'))
    OR (lower(trim(f.contractor)) = 'mtl'  AND lower(replace(trim(f.site), ' ', '')) IN ('bmo1'))
    OR (lower(trim(f.contractor)) = 'mtn'  AND lower(replace(trim(f.site), ' ', '')) IN ('smo'))
    OR (lower(trim(f.contractor)) = 'pama' AND lower(replace(trim(f.site), ' ', '')) IN ('bmo2', 'gmo'))
    OR (lower(trim(f.contractor)) = 'bar'  AND lower(replace(trim(f.site), ' ', '')) IN ('bmo3'))
  )
  [[AND f.tanggal >= {{start_date}}]]
  [[AND f.tanggal <= {{end_date}}]]
  [[AND f.site = ANY(STRING_TO_ARRAY({{site}}, ','))]]
  [[AND f.contractor = ANY(STRING_TO_ARRAY({{contractor}}, ','))]]
GROUP BY f.tanggal, f.site, f.contractor, material
ORDER BY f.tanggal DESC, f.site, f.contractor, material;
