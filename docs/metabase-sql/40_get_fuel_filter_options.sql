-- Metabase Question #40 — Fuel Dashboard — Filter Options (get_fuel_filter_options)
-- Collection : Fuel Monitoring Dashboard (API) (id 11)
-- Database   : id 10 (OLAP Datamart)
-- Diubah terakhir di Metabase: 2026-09-18T07:11:07.835919Z
-- Dibackup dari GET /api/card/40 pada 2026-12-11. SALINAN BACKUP — sumber kebenaran tetap di Metabase;
-- bila SQL di Metabase diubah, perbarui file ini (lihat docs/TSD.md §11.1).
-- Template tags:
--   (tidak ada)
-- ============================================================================
SELECT json_build_object(
  'sites', (SELECT COALESCE(array_agg(DISTINCT f.site ORDER BY f.site), '{}') FROM public.fuel_equipment f WHERE f.site IS NOT NULL AND f."ob_/_coal_category" IN ('OB','Coal') AND f."pengisian_fuel_(liter)" IS NOT NULL),
  'contractors', (SELECT COALESCE(array_agg(DISTINCT f.contractor ORDER BY f.contractor), '{}') FROM public.fuel_equipment f WHERE f.contractor IS NOT NULL AND f."ob_/_coal_category" IN ('OB','Coal') AND f."pengisian_fuel_(liter)" IS NOT NULL),
  'aktivitas', (SELECT COALESCE(array_agg(DISTINCT f.aktivitas ORDER BY f.aktivitas), '{}') FROM public.fuel_equipment f WHERE f.aktivitas ~ '^[A-Za-z]' AND f."ob_/_coal_category" IN ('OB','Coal') AND f."pengisian_fuel_(liter)" IS NOT NULL),
  'equipment_models', (SELECT COALESCE(array_agg(DISTINCT f.equipment_model ORDER BY f.equipment_model), '{}') FROM public.fuel_equipment f WHERE f.equipment_model IS NOT NULL AND f."ob_/_coal_category" IN ('OB','Coal') AND f."pengisian_fuel_(liter)" IS NOT NULL),
  'nomor_lambung', (SELECT COALESCE(array_agg(DISTINCT f.nomor_lambung ORDER BY f.nomor_lambung), '{}') FROM public.fuel_equipment f WHERE f.nomor_lambung IS NOT NULL)
) AS result;
