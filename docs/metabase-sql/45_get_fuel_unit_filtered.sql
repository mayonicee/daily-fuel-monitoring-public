-- Metabase Question #45 — Fuel Dashboard — Fuel Ratio per Unit (get_fuel_unit_filtered)
-- Collection : Fuel Monitoring Dashboard (API) (id 11)
-- Database   : id 10 (OLAP Datamart)
-- Diubah terakhir di Metabase: 2026-09-28T00:43:34.966276Z
-- Dibackup dari GET /api/card/45 pada 2026-12-11. SALINAN BACKUP — sumber kebenaran tetap di Metabase;
-- bila SQL di Metabase diubah, perbarui file ini (lihat docs/TSD.md §11.1).
-- Template tags:
--   {{aktivitas}}  id=ee810a99-764d-42ab-ac34-7d7aecf559cf  type=text  required=False
--   {{start_date}}  id=20d6f3cf-acbd-46cf-a56a-3b5330467f8b  type=text  required=False
--   {{end_date}}  id=85a69f1f-862c-4465-9554-338fac2d5931  type=text  required=False
--   {{site}}  id=a859da8a-7956-4af1-89ca-0e0e24e9a6b1  type=text  required=False
--   {{contractor}}  id=1ab720e8-6618-405b-ac87-660b5fa1fc3a  type=text  required=False
--   {{equipment_model}}  id=1f04be9f-b88c-474e-adac-39c4a3cdc412  type=text  required=False
--   {{nomor_lambung}}  id=c373da5b-f91e-45f1-a2dc-cefd8a587eba  type=text  required=False
-- ============================================================================
WITH base AS (
  SELECT
    f.nomor_lambung,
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
    AND f.nomor_lambung IS NOT NULL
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
    [[AND f.nomor_lambung = ANY(STRING_TO_ARRAY({{nomor_lambung}}, ','))]]
)
SELECT
  nomor_lambung,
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
GROUP BY nomor_lambung, category
ORDER BY volume DESC NULLS LAST;
