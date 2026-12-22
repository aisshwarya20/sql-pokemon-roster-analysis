-- 05_best_pick_per_type.sql
-- Question: if you could pick one non-legendary pokemon of each type, which gives the most
-- stats, and how far ahead of a typical member of that type is it?
-- A dual-type pokemon competes in both of its types.
-- Ties on stat total are broken by speed (faster usually acts first), then by name.
-- Technique: UNION ALL to unpivot two type slots, ROW_NUMBER per partition, window AVG.

WITH by_type AS (                       -- each fully evolved regular pokemon under each of its types
    SELECT primary_type AS type_name, species_name, stat_total, speed
    FROM v_pokemon WHERE category = 'Regular' AND is_fully_evolved = 1
    UNION ALL
    SELECT secondary_type, species_name, stat_total, speed
    FROM v_pokemon WHERE category = 'Regular' AND is_fully_evolved = 1
                     AND secondary_type IS NOT NULL
),
ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY type_name
                              ORDER BY stat_total DESC, speed DESC, species_name) AS pick_rank,
           AVG(stat_total) OVER (PARTITION BY type_name)                          AS type_avg,
           COUNT(*)        OVER (PARTITION BY type_name)                          AS type_n
    FROM by_type
)
SELECT b.type_name,
       b.species_name               AS best_pick,
       b.stat_total,
       r.species_name               AS runner_up,
       r.stat_total                 AS runner_up_total,
       ROUND(b.type_avg)            AS type_average,
       b.stat_total - ROUND(b.type_avg) AS lead_over_average,
       b.type_n                     AS pokemon_of_type
FROM ranked b
JOIN ranked r ON r.type_name = b.type_name AND r.pick_rank = 2
WHERE b.pick_rank = 1
ORDER BY b.stat_total DESC, b.type_name;
