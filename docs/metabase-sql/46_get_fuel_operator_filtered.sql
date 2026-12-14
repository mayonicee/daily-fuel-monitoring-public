-- Metabase Question #46 — Fuel Dashboard — Fuel Ratio per Operator (get_fuel_operator_filtered)
-- Collection : Fuel Monitoring Dashboard (API) (id 11)
-- Database   : id 10 (OLAP Datamart)
-- Diubah terakhir di Metabase: 2026-09-28T00:44:03.550707Z
-- Dibackup dari GET /api/card/46 pada 2026-12-11. SALINAN BACKUP — sumber kebenaran tetap di Metabase;
-- bila SQL di Metabase diubah, perbarui file ini (lihat docs/TSD.md §11.1).
-- Template tags:
--   {{aktivitas}}  id=154c48f0-2cae-4533-b384-900abaafaf9f  type=text  required=False
--   {{start_date}}  id=e5c778d6-e8a8-4710-89eb-626c0da501c4  type=text  required=False
--   {{end_date}}  id=2f0d66bb-f7b8-4b74-871b-a70b8929b95f  type=text  required=False
--   {{site}}  id=7361f5fc-379b-4fce-a377-396805860e1d  type=text  required=False
--   {{contractor}}  id=5d6f581a-6884-41aa-83d9-d2bf9214a733  type=text  required=False
--   {{equipment_model}}  id=27387fcc-d42c-42ea-9c95-37732f92afb7  type=text  required=False
--   {{operator}}  id=8bc9d2f8-1e0a-4195-aa8d-6ed21683c0e3  type=text  required=False
-- ============================================================================
WITH base AS (
  SELECT
    f.nama_operator,
    f."ob_/_coal_category" AS category,
    CASE WHEN f.verified_volume_tonase > 1 THEN f.verified_pengisian_fuel ELSE 0 END AS fuel_for_ratio,
    CASE WHEN f.verified_volume_tonase > 1 THEN f.verified_volume_tonase ELSE 0 END AS vol_for_ratio,
    CASE WHEN f.verified_hm > 0.5 THEN f.verified_pengisian_fuel ELSE 0 END AS fuel_for_fc,
    CASE WHEN f.verified_hm > 0.5 THEN f.verified_hm ELSE 0 END AS hours,
    CASE WHEN f.verified_hm > 0.5 THEN f.verified_volume_tonase ELSE 0 END AS vol_for_pty,
    CASE WHEN f."baseline_fuel_ratio_(liter/bcm_atau_liter/ton)" BETWEEN 0.01 AND 3 AND f.verified_volume_tonase > 1
         THEN f."baseline_fuel_ratio_(liter/bcm_atau_liter/ton)" * f.verified_volume_tonase ELSE 0 END AS baseline_fr_weighted,
    CASE WHEN f."baseline_fuel_ratio_(liter/bcm_atau_liter/ton)" BETWEEN 0.01 AND 3 AND f.verified_volume_tonase > 1
         THEN f.verified_volume_tonase ELSE 0 END AS baseline_fr_vol,
    CASE WHEN f."baseline_fuel_consumption_(liter/hour_atau_liter/km)" BETWEEN 0.1 AND 300 AND f.verified_hm > 0.5
         THEN f."baseline_fuel_consumption_(liter/hour_atau_liter/km)" * f.verified_hm ELSE 0 END AS baseline_fc_weighted,
    CASE WHEN f."baseline_fuel_consumption_(liter/hour_atau_liter/km)" BETWEEN 0.1 AND 300 AND f.verified_hm > 0.5
         THEN f.verified_hm ELSE 0 END AS baseline_fc_hours,
    CASE WHEN f."baseline_productivity_(bcm/hour_atau_ton/hour)" BETWEEN 1 AND 1000 AND f.verified_hm > 0.5
         THEN f."baseline_productivity_(bcm/hour_atau_ton/hour)" * f.verified_hm ELSE 0 END AS baseline_pty_weighted,
    CASE WHEN f."baseline_productivity_(bcm/hour_atau_ton/hour)" BETWEEN 1 AND 1000 AND f.verified_hm > 0.5
         THEN f.verified_hm ELSE 0 END AS baseline_pty_hours
  FROM public.fuel_equipment f
  WHERE f."ob_/_coal_category" IN ('OB', 'Coal')
    AND f.nama_operator IS NOT NULL
    AND lower(f.aktivitas) = ANY(STRING_TO_ARRAY(lower({{aktivitas}}), ','))
    AND f.tanggal >= {{start_date}}
    AND (
      (lower(trim(f.contractor)) = 'buma' AND lower(replace(trim(f.site), ' ', '')) IN ('bmo1', 'lmo'))
      OR (lower(trim(f.contractor)) = 'fad'  AND lower(replace(trim(f.site), ' ', '')) IN ('lmo'))
      OR (lower(trim(f.contractor)) = 'kdc'  AND lower(replace(trim(f.site), ' ', '')) IN ('bmo1'))
      OR (lower(trim(f.contractor)) = 'mtl'  AND lower(replace(trim(f.site), ' ', '')) IN ('bmo1'))
      OR (lower(trim(f.contractor)) = 'mtn'  AND lower(replace(trim(f.site), ' ', '')) IN ('smo'))
      OR (lower(trim(f.contractor)) = 'pama' AND lower(replace(trim(f.site), ' ', '')) IN ('bmo2', 'gmo'))
      OR (lower(trim(f.contractor)) = 'bar'  AND lower(replace(trim(f.site), ' ', '')) IN ('bmo3'))
    )
    [[AND f.tanggal <= {{end_date}}]]
    [[AND f.site = ANY(STRING_TO_ARRAY({{site}}, ','))]]
    [[AND f.contractor = ANY(STRING_TO_ARRAY({{contractor}}, ','))]]
    [[AND f.equipment_model = ANY(STRING_TO_ARRAY({{equipment_model}}, ','))]]
    [[AND f.nama_operator = ANY(STRING_TO_ARRAY({{operator}}, ','))]]
)
SELECT
  nama_operator,
  category,
  CASE WHEN SUM(vol_for_ratio) > 0 AND SUM(fuel_for_ratio) / SUM(vol_for_ratio) BETWEEN 0 AND 5
       THEN (SUM(fuel_for_ratio) / SUM(vol_for_ratio))::numeric ELSE NULL END AS fuel_ratio,
  CASE WHEN SUM(baseline_fr_vol) > 0 THEN (SUM(baseline_fr_weighted) / SUM(baseline_fr_vol))::numeric ELSE NULL END AS fuel_ratio_baseline,
  CASE WHEN SUM(hours) > 0 AND SUM(fuel_for_fc) / SUM(hours) BETWEEN 0 AND 300
       THEN (SUM(fuel_for_fc) / SUM(hours))::numeric ELSE NULL END AS fuel_consumption,
  CASE WHEN SUM(baseline_fc_hours) > 0 THEN (SUM(baseline_fc_weighted) / SUM(baseline_fc_hours))::numeric ELSE NULL END AS fuel_consumption_baseline,
  CASE WHEN SUM(hours) > 0 THEN (SUM(vol_for_pty) / SUM(hours))::numeric ELSE NULL END AS productivity,
  CASE WHEN SUM(baseline_pty_hours) > 0 THEN (SUM(baseline_pty_weighted) / SUM(baseline_pty_hours))::numeric ELSE NULL END AS productivity_baseline,
  SUM(vol_for_ratio)::numeric AS volume
FROM base
GROUP BY nama_operator, category
ORDER BY volume DESC NULLS LAST;
