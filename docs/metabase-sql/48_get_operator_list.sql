-- Metabase Question #48 — Fuel Dashboard — Daftar Operator (get_operator_list)
-- Collection : Fuel Monitoring Dashboard (API) (id 11)
-- Database   : id 10 (OLAP Datamart)
-- Diubah terakhir di Metabase: 2026-09-22T03:04:03.164183Z
-- Dibackup dari GET /api/card/48 pada 2026-12-11. SALINAN BACKUP — sumber kebenaran tetap di Metabase;
-- bila SQL di Metabase diubah, perbarui file ini (lihat docs/TSD.md §11.1).
-- Template tags:
--   (tidak ada)
-- ============================================================================
SELECT DISTINCT f.nama_operator
FROM public.fuel_equipment f
WHERE f.nama_operator IS NOT NULL AND TRIM(f.nama_operator) <> ''
ORDER BY f.nama_operator;
