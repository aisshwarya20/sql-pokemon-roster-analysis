-- 10_legendary_premium.sql
-- Question: how big is the "legendary premium", and do the source flags tell the whole story?
-- Segments are built with CASE. The last segment flags regular pokemon with a stat total of 570
-- or more that are not first or second stages: the PokéAPI flags do not mark groups such as
-- Ultra Beasts or Paradox pokemon as legendary, so some of them sit in "Regular".
-- "Elite" = a stat total of 570 or more. A fixed threshold is used rather than "top 100" because
-- stat totals tie a lot (dozens of pokemon sit at exactly 570 or 600), so a top-N cut would
-- split ties arbitrarily.
-- Technique: CASE segmentation, window SUM for the share of all elite pokemon, conditional aggregation.

WITH ranked AS (
    SELECT *,
           CASE WHEN category = 'Mythical'  THEN '1. Mythical'
                WHEN category = 'Legendary' THEN '2. Legendary'
                WHEN is_fully_evolved = 1 AND stat_total >= 570 THEN '3. Regular, final form, 570+'
                WHEN is_fully_evolved = 1 THEN '4. Regular, final form, under 570'
                ELSE '5. Regular, can still evolve' END AS segment
    FROM v_pokemon
),
seg AS (
    SELECT segment,
           COUNT(*)                 AS pokemon,
           ROUND(AVG(stat_total))   AS avg_stat_total,
           MIN(stat_total)          AS min_total,
           MAX(stat_total)          AS max_total,
           ROUND(AVG(capture_rate)) AS avg_capture_rate,   -- 3 = hardest to catch, 255 = easiest
           SUM(stat_total >= 570)   AS elite_570_plus
    FROM ranked
    GROUP BY segment
)
SELECT *,
       ROUND(100.0 * elite_570_plus / SUM(elite_570_plus) OVER (), 1) AS share_of_all_elite_pct
FROM seg
ORDER BY segment;
