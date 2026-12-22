-- 03_stat_total_distribution.sql
-- Question: how are base stat totals distributed, and has each new generation got stronger
-- ("power creep")?
-- Peer group: fully evolved, non-legendary, non-mythical pokemon. Comparing a first-stage
-- pokemon with a final form, or with a legendary, would mix different products.
--
-- SQLite has no PERCENTILE_CONT, so percentiles use the nearest-rank method:
-- the p-th percentile is the value at position CEIL(p x n) when the group is sorted.
-- Technique: ROW_NUMBER and COUNT as window functions, conditional aggregation, LAG.

WITH peers AS (
    SELECT generation_id, generation_name, stat_total,
           ROW_NUMBER() OVER (PARTITION BY generation_id ORDER BY stat_total) AS rn,
           COUNT(*)     OVER (PARTITION BY generation_id)                     AS n
    FROM v_pokemon
    WHERE category = 'Regular' AND is_fully_evolved = 1
),
summary AS (
    SELECT generation_id, generation_name,
           MAX(n)                                                    AS pokemon,
           ROUND(AVG(stat_total), 1)                                 AS mean_total,
           MAX(CASE WHEN rn = CAST(CEIL(0.25 * n) AS INT) THEN stat_total END) AS p25,
           MAX(CASE WHEN rn = CAST(CEIL(0.50 * n) AS INT) THEN stat_total END) AS median,
           MAX(CASE WHEN rn = CAST(CEIL(0.75 * n) AS INT) THEN stat_total END) AS p75,
           MAX(CASE WHEN rn = CAST(CEIL(0.90 * n) AS INT) THEN stat_total END) AS p90,
           MAX(stat_total)                                           AS max_total
    FROM peers
    GROUP BY generation_id, generation_name
)
SELECT generation_name, pokemon, mean_total, p25, median, p75, p90, max_total,
       -- change in the median against the previous generation
       median - LAG(median) OVER (ORDER BY generation_id) AS median_change_vs_prev_gen
FROM summary
ORDER BY generation_id;
