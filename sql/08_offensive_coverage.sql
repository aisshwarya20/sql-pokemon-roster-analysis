-- 08_offensive_coverage.sql
-- Question: if a team can only bring moves of two attacking types, which pair hits the most of
-- the real roster for super-effective damage?
-- Measured against the 1,025 actual pokemon (with their real dual typings), not the 18 types
-- in the abstract, because the roster is what you will actually face.
-- "Walled" = neither attacking type does even normal damage (best multiplier below 1).
-- Technique: self-join for unique pairs (a < b), CROSS JOIN against the roster, MAX(CASE ...),
-- window RANK.

WITH defender AS (                        -- each pokemon's multiplier from every attacking type
    SELECT pt1.pokemon_id, e1.attacking_type_id AS attacker,
           e1.multiplier * COALESCE(e2.multiplier, 1) AS mult
    FROM pokemon_types pt1
    JOIN type_efficacy e1 ON e1.defending_type_id = pt1.type_id
    LEFT JOIN pokemon_types pt2 ON pt2.pokemon_id = pt1.pokemon_id AND pt2.slot = 2
    LEFT JOIN type_efficacy e2 ON e2.defending_type_id = pt2.type_id
                              AND e2.attacking_type_id = e1.attacking_type_id
    WHERE pt1.slot = 1
),
pairs AS (                                -- 18 choose 2 = 153 unique pairs
    SELECT a.type_id AS a, b.type_id AS b
    FROM types a JOIN types b ON a.type_id < b.type_id
),
best_hit AS (                             -- for each pair and pokemon, the better of the two attacks
    SELECT p.a, p.b, d.pokemon_id,
           MAX(d.mult) AS best_mult
    FROM pairs p
    JOIN defender d ON d.attacker IN (p.a, p.b)
    GROUP BY p.a, p.b, d.pokemon_id
),
coverage AS (
    SELECT a, b,
           SUM(best_mult >= 2) AS super_effective_on,
           SUM(best_mult < 1)  AS walled_by,
           COUNT(*)            AS roster
    FROM best_hit
    GROUP BY a, b
)
SELECT RANK() OVER (ORDER BY super_effective_on DESC, walled_by ASC) AS rank,
       ta.type_name || ' + ' || tb.type_name AS attacking_pair,
       super_effective_on,
       ROUND(100.0 * super_effective_on / roster, 1) AS super_effective_pct,
       walled_by
FROM coverage c
JOIN types ta ON ta.type_id = c.a
JOIN types tb ON tb.type_id = c.b
ORDER BY rank
LIMIT 10;
