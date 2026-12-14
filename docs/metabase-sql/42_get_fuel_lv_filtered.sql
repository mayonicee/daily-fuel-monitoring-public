-- Metabase Question #42 — Fuel Dashboard — LV/Bus/Manhaul Consumption (get_fuel_lv_filtered)
-- Collection : Fuel Monitoring Dashboard (API) (id 11)
-- Database   : id 10 (OLAP Datamart)
-- Diubah terakhir di Metabase: 2026-09-28T02:06:57.506225Z
-- Dibackup dari GET /api/card/42 pada 2026-12-11. SALINAN BACKUP — sumber kebenaran tetap di Metabase;
-- bila SQL di Metabase diubah, perbarui file ini (lihat docs/TSD.md §11.1).
-- Template tags:
--   {{site}}  id=da139d86-8d6d-44e5-b624-bb543e8238d7  type=text  required=False
--   {{contractor}}  id=3ce4027a-4b18-404b-9301-dd5565c6d73a  type=text  required=False
--   {{aktivitas}}  id=bbdad2c8-4aae-4524-9577-7a5a72c418fc  type=text  required=False
--   {{equipment_model}}  id=6a0fde35-3c82-48c4-86f2-3d61891e1b31  type=text  required=False
--   {{nomor_lambung}}  id=8beef72e-5c09-4abb-9626-284dcda16644  type=text  required=False
--   {{start_date}}  id=86450bf0-c07e-486a-a1d7-e6630547899e  type=text  required=False
--   {{end_date}}  id=a399f0e4-e61c-4336-b61a-27243cab5311  type=text  required=False
-- ============================================================================
SELECT
  f.tanggal AS minggu,
  f."ob_/_coal_category" AS category,
  CASE
    WHEN SUM(CASE WHEN (f.is_valid_odo OR f."odometer_akhir_shift_(km)" < f."odometer_awal_shift_(km)") AND ABS(f."odometer_akhir_shift_(km)" - f."odometer_awal_shift_(km)") BETWEEN 0 AND 500 THEN ABS(f."odometer_akhir_shift_(km)" - f."odometer_awal_shift_(km)") ELSE 0 END) > 5
    THEN SUM(f."pengisian_fuel_(liter)") / SUM(CASE WHEN (f.is_valid_odo OR f."odometer_akhir_shift_(km)" < f."odometer_awal_shift_(km)") AND ABS(f."odometer_akhir_shift_(km)" - f."odometer_awal_shift_(km)") BETWEEN 0 AND 500 THEN ABS(f."odometer_akhir_shift_(km)" - f."odometer_awal_shift_(km)") ELSE 0 END)
    ELSE NULL
  END AS consumption,
  CASE
    WHEN SUM(CASE WHEN f."baseline_fuel_consumption_(liter/hour_atau_liter/km)" BETWEEN 0.01 AND 30 AND (f.is_valid_odo OR f."odometer_akhir_shift_(km)" < f."odometer_awal_shift_(km)") AND ABS(f."odometer_akhir_shift_(km)" - f."odometer_awal_shift_(km)") BETWEEN 0 AND 500 THEN ABS(f."odometer_akhir_shift_(km)" - f."odometer_awal_shift_(km)") ELSE 0 END) > 5
    THEN SUM(CASE WHEN f."baseline_fuel_consumption_(liter/hour_atau_liter/km)" BETWEEN 0.01 AND 30 AND (f.is_valid_odo OR f."odometer_akhir_shift_(km)" < f."odometer_awal_shift_(km)") AND ABS(f."odometer_akhir_shift_(km)" - f."odometer_awal_shift_(km)") BETWEEN 0 AND 500 THEN f."baseline_fuel_consumption_(liter/hour_atau_liter/km)" * ABS(f."odometer_akhir_shift_(km)" - f."odometer_awal_shift_(km)") ELSE 0 END)
      / SUM(CASE WHEN f."baseline_fuel_consumption_(liter/hour_atau_liter/km)" BETWEEN 0.01 AND 30 AND (f.is_valid_odo OR f."odometer_akhir_shift_(km)" < f."odometer_awal_shift_(km)") AND ABS(f."odometer_akhir_shift_(km)" - f."odometer_awal_shift_(km)") BETWEEN 0 AND 500 THEN ABS(f."odometer_akhir_shift_(km)" - f."odometer_awal_shift_(km)") ELSE 0 END)
    ELSE NULL
  END AS baseline,
  f.site,
  f.contractor
FROM public.fuel_equipment f
WHERE f.equipment_type IN ('Light Vehicle', 'Bus', 'Manhaul')
  AND f."ob_/_coal_category" IN ('OB', 'Coal')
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
