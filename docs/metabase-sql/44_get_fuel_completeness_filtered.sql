-- Metabase Question #44 — Fuel Dashboard — Kelengkapan Data (get_fuel_completeness_filtered)
-- Collection : Fuel Monitoring Dashboard (API) (id 11)
-- Database   : id 10 (OLAP Datamart)
-- Diubah terakhir di Metabase: 2026-09-18T07:11:48.422608Z
-- Dibackup dari GET /api/card/44 pada 2026-12-11. SALINAN BACKUP — sumber kebenaran tetap di Metabase;
-- bila SQL di Metabase diubah, perbarui file ini (lihat docs/TSD.md §11.1).
-- Template tags:
--   {{site}}  id=0d718256-15bc-4d65-ba72-ca3a6ee4dccf  type=text  required=False
--   {{contractor}}  id=21a602b9-258f-4bc7-8e3c-c4a82ddc7e9f  type=text  required=False
--   {{aktivitas}}  id=066b6589-abdb-40f6-a60d-a44da4f3519c  type=text  required=False
--   {{equipment_model}}  id=fd1ab1b8-a0b0-43e4-a996-76d6de738cf9  type=text  required=False
--   {{nomor_lambung}}  id=e9e99246-f136-45e6-8572-002e650fa767  type=text  required=False
--   {{start_date}}  id=a630cf41-60e2-452c-b42f-9632bd3ea4ed  type=text  required=False
--   {{end_date}}  id=3d3fb026-844d-482b-a756-a9bc16989a2a  type=text  required=False
-- ============================================================================
WITH filtered AS (
  SELECT
    NULLIF(TRIM(fe.contractor), '') AS contractor,
    NULLIF(TRIM(fe.site), '') AS site,
    NULLIF(TRIM(fe."ob_/_coal_category"), '') AS material,
    fe.tanggal,
    CASE
      WHEN lower(trim(coalesce(fe.aktivitas, ''))) LIKE '%other company%'
        OR lower(trim(coalesce(fe.aktivitas, ''))) LIKE '%support other%' THEN 'Support Other Company'
      WHEN lower(trim(coalesce(fe.aktivitas, ''))) ~ '(^|[^a-z])hauling([^a-z]|$)'
        OR lower(trim(coalesce(fe.aktivitas, ''))) ~ '(^|[^a-z])haul([^a-z]|$)' THEN 'Hauling'
      WHEN lower(trim(coalesce(fe.aktivitas, ''))) ~ '(^|[^a-z])loading([^a-z]|$)'
        OR lower(trim(coalesce(fe.aktivitas, ''))) ~ '(^|[^a-z])load([^a-z]|$)' THEN 'Loading'
      WHEN lower(trim(coalesce(fe.aktivitas, ''))) LIKE '%support%' THEN 'Support'
      ELSE NULL
    END AS parameter,
    (
      fe.verified_pengisian_fuel IS NOT NULL
      AND fe.verified_volume_tonase IS NOT NULL
      AND fe.verified_hm IS NOT NULL
      AND NULLIF(TRIM(fe.nama_operator), '') IS NOT NULL
      AND NULLIF(TRIM(fe.nomor_lambung), '') IS NOT NULL
      AND fe."volume_(bcm)_/_tonase_(ton)_produksi" IS NOT NULL
      AND fe."hm_awal_shift_(hr)" IS NOT NULL
      AND fe."hm_akhir_shift_(hr)" IS NOT NULL
    ) AS is_complete
  FROM public.fuel_equipment fe
  WHERE 1 = 1
    [[AND fe.site = ANY(STRING_TO_ARRAY({{site}}, ','))]]
    [[AND fe.contractor = ANY(STRING_TO_ARRAY({{contractor}}, ','))]]
    [[AND lower(fe.aktivitas) = ANY(STRING_TO_ARRAY(lower({{aktivitas}}), ','))]]
    [[AND fe.equipment_model = ANY(STRING_TO_ARRAY({{equipment_model}}, ','))]]
    [[AND fe.nomor_lambung = ANY(STRING_TO_ARRAY({{nomor_lambung}}, ','))]]
    [[AND fe.tanggal >= {{start_date}}]]
    [[AND fe.tanggal <= {{end_date}}]]
    AND NOT (
      lower(trim(coalesce(fe.contractor, ''))) = 'pama'
      AND (trim(coalesce(fe.site, '')) = '' OR lower(trim(coalesce(fe.site, ''))) IN ('bmo1', 'bmo3'))
    )
),
normalized AS (
  SELECT
    contractor, site, tanggal, parameter, is_complete,
    CASE
      WHEN lower(material) = 'ob' OR lower(material) LIKE 'ob %' THEN 'OB'
      WHEN lower(material) = 'coal' OR lower(material) LIKE 'coal %' THEN 'Coal'
      WHEN lower(material) IN ('other', 'others') OR lower(material) LIKE 'other %' THEN 'Others'
      WHEN material IS NULL THEN 'Others'
      ELSE material
    END AS material
  FROM filtered
  WHERE parameter IS NOT NULL
)
SELECT
  contractor, site, material,
  MAX(tanggal) AS last_date,
  COUNT(*) AS row_count,
  COUNT(*) FILTER (WHERE parameter = 'Hauling' AND is_complete) AS hauling_complete,
  COUNT(*) FILTER (WHERE parameter = 'Hauling') AS hauling_total,
  COUNT(*) FILTER (WHERE parameter = 'Loading' AND is_complete) AS loading_complete,
  COUNT(*) FILTER (WHERE parameter = 'Loading') AS loading_total,
  COUNT(*) FILTER (WHERE parameter = 'Support' AND is_complete) AS support_complete,
  COUNT(*) FILTER (WHERE parameter = 'Support') AS support_total,
  COUNT(*) FILTER (WHERE parameter = 'Support Other Company' AND is_complete) AS support_other_company_complete,
  COUNT(*) FILTER (WHERE parameter = 'Support Other Company') AS support_other_company_total
FROM normalized
GROUP BY contractor, site, material
ORDER BY contractor, site, material;
