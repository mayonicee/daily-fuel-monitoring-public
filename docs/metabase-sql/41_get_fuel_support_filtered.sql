-- Metabase Question #41 — Fuel Dashboard — Support Consumption (get_fuel_support_filtered)
-- Collection : Fuel Monitoring Dashboard (API) (id 11)
-- Database   : id 10 (OLAP Datamart)
-- Diubah terakhir di Metabase: 2026-09-28T02:06:56.499232Z
-- Dibackup dari GET /api/card/41 pada 2026-12-11. SALINAN BACKUP — sumber kebenaran tetap di Metabase;
-- bila SQL di Metabase diubah, perbarui file ini (lihat docs/TSD.md §11.1).
-- Template tags:
--   {{site}}  id=36b82ab1-aa92-422d-ae65-cc10351acccb  type=text  required=False
--   {{contractor}}  id=09790477-b27e-49ff-a420-8423ce8f6cb1  type=text  required=False
--   {{aktivitas}}  id=1acb5978-31a4-4188-b96a-3063998138e2  type=text  required=False
--   {{equipment_model}}  id=5945854e-75e4-49de-8298-d93ff4e35375  type=text  required=False
--   {{nomor_lambung}}  id=2008ea17-3f79-4f24-9ab6-1b7794731148  type=text  required=False
--   {{start_date}}  id=f578c7a2-d25e-41b9-a1ce-2478af1e25eb  type=text  required=False
--   {{end_date}}  id=eb7264c0-ae13-4a71-97c8-fd06c1bd7d0a  type=text  required=False
-- ============================================================================
SELECT
  f.tanggal AS minggu,
  f."ob_/_coal_category" AS category,
  CASE
    WHEN SUM(CASE WHEN (f.is_valid_hm OR f."hm_akhir_shift_(hr)" < f."hm_awal_shift_(hr)") AND ABS(f."hm_akhir_shift_(hr)" - f."hm_awal_shift_(hr)") BETWEEN 0 AND 24 THEN ABS(f."hm_akhir_shift_(hr)" - f."hm_awal_shift_(hr)") ELSE 0 END) > 5
    THEN SUM(f."pengisian_fuel_(liter)") / SUM(CASE WHEN (f.is_valid_hm OR f."hm_akhir_shift_(hr)" < f."hm_awal_shift_(hr)") AND ABS(f."hm_akhir_shift_(hr)" - f."hm_awal_shift_(hr)") BETWEEN 0 AND 24 THEN ABS(f."hm_akhir_shift_(hr)" - f."hm_awal_shift_(hr)") ELSE 0 END)
    ELSE NULL
  END AS consumption,
  CASE
    WHEN SUM(CASE WHEN f."baseline_fuel_consumption_(liter/hour_atau_liter/km)" BETWEEN 0.1 AND 150 AND (f.is_valid_hm OR f."hm_akhir_shift_(hr)" < f."hm_awal_shift_(hr)") AND ABS(f."hm_akhir_shift_(hr)" - f."hm_awal_shift_(hr)") BETWEEN 0 AND 24 THEN ABS(f."hm_akhir_shift_(hr)" - f."hm_awal_shift_(hr)") ELSE 0 END) > 5
    THEN SUM(CASE WHEN f."baseline_fuel_consumption_(liter/hour_atau_liter/km)" BETWEEN 0.1 AND 150 AND (f.is_valid_hm OR f."hm_akhir_shift_(hr)" < f."hm_awal_shift_(hr)") AND ABS(f."hm_akhir_shift_(hr)" - f."hm_awal_shift_(hr)") BETWEEN 0 AND 24 THEN f."baseline_fuel_consumption_(liter/hour_atau_liter/km)" * ABS(f."hm_akhir_shift_(hr)" - f."hm_awal_shift_(hr)") ELSE 0 END)
      / SUM(CASE WHEN f."baseline_fuel_consumption_(liter/hour_atau_liter/km)" BETWEEN 0.1 AND 150 AND (f.is_valid_hm OR f."hm_akhir_shift_(hr)" < f."hm_awal_shift_(hr)") AND ABS(f."hm_akhir_shift_(hr)" - f."hm_awal_shift_(hr)") BETWEEN 0 AND 24 THEN ABS(f."hm_akhir_shift_(hr)" - f."hm_awal_shift_(hr)") ELSE 0 END)
    ELSE NULL
  END AS baseline,
  f.site,
  f.contractor
FROM public.fuel_equipment f
WHERE f.aktivitas ILIKE '%support%'
  AND f."ob_/_coal_category" IN ('OB','Coal')
  AND f."pengisian_fuel_(liter)" IS NOT NULL
  [[AND f.site = ANY(STRING_TO_ARRAY({{site}}, ','))]]
  [[AND f.contractor = ANY(STRING_TO_ARRAY({{contractor}}, ','))]]
  [[AND lower(f.aktivitas) = ANY(STRING_TO_ARRAY(lower({{aktivitas}}), ','))]]
  [[AND f.equipment_model = ANY(STRING_TO_ARRAY({{equipment_model}}, ','))]]
  [[AND f.nomor_lambung = ANY(STRING_TO_ARRAY({{nomor_lambung}}, ','))]]
  [[AND f.tanggal >= {{start_date}}]]
  [[AND f.tanggal <= {{end_date}}]]
GROUP BY f.tanggal, f."ob_/_coal_category", f.site, f.contractor
ORDER BY f.tanggal, f."ob_/_coal_category", f.site, f.contractor;
