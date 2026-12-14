-- Metabase Question #43 — Fuel Dashboard — Fuel Ratio OB/Coal (get_fuel_ratio_filtered)
-- Collection : Fuel Monitoring Dashboard (API) (id 11)
-- Database   : id 10 (OLAP Datamart)
-- Diubah terakhir di Metabase: 2026-09-18T07:11:26.685507Z
-- Dibackup dari GET /api/card/43 pada 2026-12-11. SALINAN BACKUP — sumber kebenaran tetap di Metabase;
-- bila SQL di Metabase diubah, perbarui file ini (lihat docs/TSD.md §11.1).
-- Template tags:
--   {{aktivitas}}  id=3f37d35d-5777-4133-8ac3-1b9237892cf1  type=text  required=False
--   {{site}}  id=93e0f9fa-846b-4f9c-981d-bd27f3fb87b2  type=text  required=False
--   {{contractor}}  id=1ae2d3fc-c1bd-4de3-979b-db7f6a2d1c05  type=text  required=False
--   {{equipment_model}}  id=a5396bd3-1874-4bc0-a405-8611c4cf9a7f  type=text  required=False
--   {{nomor_lambung}}  id=f33dcb69-b9ce-47ae-9fe1-19915aba5896  type=text  required=False
--   {{start_date}}  id=e063a108-294b-4735-9983-a5a5673851ab  type=text  required=False
--   {{end_date}}  id=d5c76d46-4ac4-4a0e-b7db-1d0297312729  type=text  required=False
-- ============================================================================
WITH base AS (
  SELECT
    f.tanggal AS minggu,
    f.site,
    f.contractor,
    f."ob_/_coal_category" AS category,
    f."pengisian_fuel_(liter)" AS fuel,
    f."volume_(bcm)_/_tonase_(ton)_produksi" AS vol,
    CASE
      WHEN f."baseline_fuel_ratio_(liter/bcm_atau_liter/ton)" BETWEEN 0.01 AND 3
      THEN f."baseline_fuel_ratio_(liter/bcm_atau_liter/ton)" * f."volume_(bcm)_/_tonase_(ton)_produksi"
      ELSE 0
    END AS baseline_weighted,
    CASE
      WHEN f."baseline_fuel_ratio_(liter/bcm_atau_liter/ton)" BETWEEN 0.01 AND 3
      THEN f."volume_(bcm)_/_tonase_(ton)_produksi"
      ELSE 0
    END AS baseline_vol
  FROM public.fuel_equipment f
  WHERE f."ob_/_coal_category" IN ('OB', 'Coal')
    AND f."pengisian_fuel_(liter)" IS NOT NULL
    AND lower(f.aktivitas) = ANY(STRING_TO_ARRAY(lower({{aktivitas}}), ','))
    [[AND f.site = ANY(STRING_TO_ARRAY({{site}}, ','))]]
    [[AND f.contractor = ANY(STRING_TO_ARRAY({{contractor}}, ','))]]
    [[AND f.equipment_model = ANY(STRING_TO_ARRAY({{equipment_model}}, ','))]]
    [[AND f.nomor_lambung = ANY(STRING_TO_ARRAY({{nomor_lambung}}, ','))]]
    [[AND f.tanggal >= {{start_date}}]]
    [[AND f.tanggal <= {{end_date}}]]
)
SELECT
  minggu, category,
  SUM(fuel)::numeric AS fuel,
  SUM(vol)::numeric AS vol,
  CASE WHEN SUM(baseline_vol) > 0 THEN (SUM(baseline_weighted) / SUM(baseline_vol))::numeric ELSE NULL END AS baseline_ratio,
  site, contractor
FROM base
GROUP BY minggu, category, site, contractor
ORDER BY minggu, category, site, contractor;
