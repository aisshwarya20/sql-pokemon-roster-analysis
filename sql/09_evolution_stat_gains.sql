-- 09_evolution_stat_gains.sql
-- Question: how much stronger does a pokemon get when it evolves, and which evolutions are the
-- biggest upgrades?
-- Evolution stage is found with a recursive CTE that walks each family tree from its first
-- stage (evolves_from_species_id IS NULL). Baby pokemon count as their own first stage.
-- Technique: recursive CTE, self-join (child to parent), window AVG per step, RANK.

WITH RECURSIVE stage AS (
    SELECT species_id, 1 AS stage
    FROM species WHERE evolves_from_species_id IS NULL
    UNION ALL
    SELECT s.species_id, st.stage + 1
    FROM species s JOIN stage st ON s.evolves_from_species_id = st.species_id
),
steps AS (                                       -- one row per evolution (parent -> child)
    SELECT par.species_name AS from_pokemon,
           chi.species_name AS to_pokemon,
           'Stage ' || ps.stage || ' to ' || (ps.stage + 1) AS step,
           par.stat_total AS from_total,
           chi.stat_total AS to_total,
           chi.stat_total - par.stat_total AS gain
    FROM species s
    JOIN v_pokemon chi ON chi.species_id = s.species_id
    JOIN v_pokemon par ON par.species_id = s.evolves_from_species_id
    JOIN stage ps      ON ps.species_id = s.evolves_from_species_id
),
scored AS (
    SELECT *,
           ROUND(AVG(gain) OVER (PARTITION BY step)) AS avg_gain_for_step,
           COUNT(*)        OVER (PARTITION BY step)  AS evolutions_in_step,
           RANK() OVER (ORDER BY gain DESC)          AS gain_rank
    FROM steps
)
SELECT gain_rank, from_pokemon, to_pokemon, step, from_total, to_total, gain,
       ROUND(100.0 * gain / from_total) AS gain_pct,
       avg_gain_for_step, evolutions_in_step
FROM scored
WHERE gain_rank <= 10
ORDER BY gain_rank, from_pokemon;
