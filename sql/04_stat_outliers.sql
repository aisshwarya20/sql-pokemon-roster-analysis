-- 04_stat_outliers.sql
-- Question: which pokemon are unusually strong or weak for their peer group?
-- Outlier rule: a z-score, (value - peer mean) / peer standard deviation.
-- |z| > 2 is unusual; |z| > 3 is rare.
-- SQLite has no STDDEV, so it is built from the identity  var = E[x^2] - (E[x])^2.
-- Technique: window AVG over the whole peer group, SQRT, RANK in both directions, UNION ALL.

WITH peers AS (
    SELECT species_name, primary_type, secondary_type, generation_name, stat_total,
           AVG(stat_total)                     OVER () AS mu,
           AVG(stat_total * stat_total * 1.0)  OVER () AS mean_sq
    FROM v_pokemon
    WHERE category = 'Regular' AND is_fully_evolved = 1
),
scored AS (
    SELECT *,
           (stat_total - mu) / SQRT(mean_sq - mu * mu) AS z,
           RANK() OVER (ORDER BY stat_total DESC) AS rank_high,
           RANK() OVER (ORDER BY stat_total ASC)  AS rank_low
    FROM peers
)
SELECT CASE WHEN rank_high <= 8 THEN 'Strongest' ELSE 'Weakest' END AS tail,
       species_name,
       primary_type || COALESCE(' / ' || secondary_type, '') AS typing,
       generation_name, stat_total,
       ROUND(z, 2) AS z_score
FROM scored
WHERE rank_high <= 8 OR rank_low <= 8
ORDER BY z DESC;
