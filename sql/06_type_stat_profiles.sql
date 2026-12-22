-- 06_type_stat_profiles.sql
-- Question: what is each type "built for"? Which stat does it lean on most, and which least,
-- compared with the average pokemon?
-- Index = type's average for a stat / all-pokemon average for that stat x 100.
-- Peer group: fully evolved regular pokemon, counted under every type they have.
-- Technique: unpivot (UNION ALL) to long format, window AVG, ROW_NUMBER to pick top and bottom.

WITH peers AS (
    SELECT primary_type AS type_name, hp, attack, defense, sp_attack, sp_defense, speed
    FROM v_pokemon WHERE category = 'Regular' AND is_fully_evolved = 1
    UNION ALL
    SELECT secondary_type, hp, attack, defense, sp_attack, sp_defense, speed
    FROM v_pokemon WHERE category = 'Regular' AND is_fully_evolved = 1
                     AND secondary_type IS NOT NULL
),
long AS (                                     -- wide to long: one row per type x stat value
              SELECT type_name, 'HP'         AS stat, hp         AS v FROM peers
    UNION ALL SELECT type_name, 'Attack',            attack          FROM peers
    UNION ALL SELECT type_name, 'Defense',           defense         FROM peers
    UNION ALL SELECT type_name, 'Sp. Attack',        sp_attack       FROM peers
    UNION ALL SELECT type_name, 'Sp. Defense',       sp_defense      FROM peers
    UNION ALL SELECT type_name, 'Speed',             speed           FROM peers
),
overall AS (SELECT stat, AVG(v) AS all_avg FROM long GROUP BY stat),
idx AS (
    SELECT l.type_name, l.stat, 100.0 * AVG(l.v) / o.all_avg AS stat_index
    FROM long l JOIN overall o ON o.stat = l.stat
    GROUP BY l.type_name, l.stat
),
ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY type_name ORDER BY stat_index DESC) AS top_rn,
           ROW_NUMBER() OVER (PARTITION BY type_name ORDER BY stat_index ASC)  AS low_rn
    FROM idx
)
SELECT hi.type_name,
       hi.stat                  AS strongest_stat,
       ROUND(hi.stat_index)     AS strongest_index,
       lo.stat                  AS weakest_stat,
       ROUND(lo.stat_index)     AS weakest_index,
       ROUND(hi.stat_index - lo.stat_index) AS spread   -- big spread = specialist, small = all-rounder
FROM ranked hi
JOIN ranked lo ON lo.type_name = hi.type_name AND lo.low_rn = 1
WHERE hi.top_rn = 1
ORDER BY spread DESC;
