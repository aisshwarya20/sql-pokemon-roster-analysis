-- 02_type_mix_by_generation.sql
-- Question: which types are over- or under-represented in each generation?
-- Think of each generation as a product release and each type as a category:
-- did a release lean into some categories and neglect others?
--
-- Representation index = (type's share of that generation) / (type's share of all 1,025) x 100.
--   100 = normal, 200 = twice as common as usual, 50 = half as common.
-- A dual-type pokemon counts once in each of its two types, so shares add up to more than 100%.
-- Technique: CTEs, window functions (SUM ... OVER) for totals, conditional aggregation to pivot.

WITH type_members AS (           -- one row per pokemon per type it has
    SELECT s.generation_id, pt.type_id
    FROM pokemon_types pt
    JOIN pokemon p ON p.pokemon_id = pt.pokemon_id
    JOIN species s ON s.species_id = p.species_id
),
gen_size AS (
    SELECT generation_id, COUNT(*) AS pokemon_in_gen
    FROM species GROUP BY generation_id
),
counts AS (
    SELECT tm.generation_id, tm.type_id, COUNT(*) AS n
    FROM type_members tm
    GROUP BY tm.generation_id, tm.type_id
),
shares AS (
    SELECT c.type_id, c.generation_id,
           1.0 * c.n / g.pokemon_in_gen AS gen_share,
           -- overall share: all members of this type / all pokemon (windowed totals)
           1.0 * SUM(c.n) OVER (PARTITION BY c.type_id)
               / (SELECT COUNT(*) FROM species)               AS overall_share
    FROM counts c
    JOIN gen_size g ON g.generation_id = c.generation_id
)
SELECT t.type_name,
       ROUND(100 * MAX(sh.overall_share), 1) AS overall_share_pct,
       -- pivot: one column per generation; missing = type absent from that generation (index 0)
       COALESCE(ROUND(MAX(CASE WHEN generation_id = 1 THEN 100 * gen_share / overall_share END)), 0) AS gen_1,
       COALESCE(ROUND(MAX(CASE WHEN generation_id = 2 THEN 100 * gen_share / overall_share END)), 0) AS gen_2,
       COALESCE(ROUND(MAX(CASE WHEN generation_id = 3 THEN 100 * gen_share / overall_share END)), 0) AS gen_3,
       COALESCE(ROUND(MAX(CASE WHEN generation_id = 4 THEN 100 * gen_share / overall_share END)), 0) AS gen_4,
       COALESCE(ROUND(MAX(CASE WHEN generation_id = 5 THEN 100 * gen_share / overall_share END)), 0) AS gen_5,
       COALESCE(ROUND(MAX(CASE WHEN generation_id = 6 THEN 100 * gen_share / overall_share END)), 0) AS gen_6,
       COALESCE(ROUND(MAX(CASE WHEN generation_id = 7 THEN 100 * gen_share / overall_share END)), 0) AS gen_7,
       COALESCE(ROUND(MAX(CASE WHEN generation_id = 8 THEN 100 * gen_share / overall_share END)), 0) AS gen_8,
       COALESCE(ROUND(MAX(CASE WHEN generation_id = 9 THEN 100 * gen_share / overall_share END)), 0) AS gen_9
FROM types t
LEFT JOIN shares sh ON sh.type_id = t.type_id
GROUP BY t.type_id, t.type_name
ORDER BY overall_share_pct DESC;
