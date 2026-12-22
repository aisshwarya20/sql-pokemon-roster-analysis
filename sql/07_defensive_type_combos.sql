-- 07_defensive_type_combos.sql
-- Question: which type combinations that actually exist are the safest and the riskiest to
-- put on a team, defensively?
-- For a dual type, the damage multiplier is the product of the two single-type multipliers
-- (for example Ice vs Grass/Flying = 2 x 2 = 4x; Ground vs Water/Flying = 2 x 0 = 0x).
-- Net score = resistances + immunities - weaknesses (4x weaknesses count twice).
-- Type order does not change the maths, so Steel / Fairy and Fairy / Steel are treated as one
-- combination (the lower type id goes first). Ties on net score go to fewer weaknesses.
-- Technique: CROSS JOIN against every attacking type, LEFT JOIN for the optional second type,
-- COALESCE, conditional SUMs, RANK in both directions.

WITH combos AS (                         -- every type combination in use, with how many pokemon have it
    SELECT CASE WHEN pt2.type_id < pt1.type_id THEN pt2.type_id ELSE pt1.type_id END AS t1,
           CASE WHEN pt2.type_id < pt1.type_id THEN pt1.type_id ELSE pt2.type_id END AS t2,
           COUNT(*) AS pokemon
    FROM pokemon_types pt1
    LEFT JOIN pokemon_types pt2 ON pt2.pokemon_id = pt1.pokemon_id AND pt2.slot = 2
    WHERE pt1.slot = 1
    GROUP BY 1, 2
),
matchups AS (                            -- combo x attacking type -> final multiplier
    SELECT c.t1, c.t2, c.pokemon, atk.type_id AS attacker,
           e1.multiplier * COALESCE(e2.multiplier, 1) AS mult
    FROM combos c
    CROSS JOIN types atk
    JOIN type_efficacy e1 ON e1.attacking_type_id = atk.type_id AND e1.defending_type_id = c.t1
    LEFT JOIN type_efficacy e2 ON e2.attacking_type_id = atk.type_id AND e2.defending_type_id = c.t2
),
scored AS (
    SELECT t1, t2, pokemon,
           SUM(mult > 1)                 AS weaknesses,
           SUM(mult = 4)                 AS four_x_weaknesses,
           SUM(mult > 0 AND mult < 1)    AS resistances,
           SUM(mult = 0)                 AS immunities,
           SUM(CASE WHEN mult = 0 THEN 1 WHEN mult < 1 THEN 1
                    WHEN mult = 4 THEN -2 WHEN mult > 1 THEN -1 ELSE 0 END) AS net_score
    FROM matchups
    GROUP BY t1, t2, pokemon
),
ranked AS (
    SELECT *,
           RANK() OVER (ORDER BY net_score DESC, weaknesses ASC) AS best_rank,
           RANK() OVER (ORDER BY net_score ASC,  weaknesses DESC) AS worst_rank
    FROM scored
)
SELECT CASE WHEN best_rank <= 6 THEN 'Safest' ELSE 'Riskiest' END AS verdict,
       ta.type_name || COALESCE(' / ' || tb.type_name, '') AS typing,
       r.pokemon AS pokemon_with_it,
       weaknesses, four_x_weaknesses, resistances, immunities, net_score
FROM ranked r
JOIN types ta ON ta.type_id = r.t1
LEFT JOIN types tb ON tb.type_id = r.t2
WHERE best_rank <= 6 OR worst_rank <= 6
ORDER BY net_score DESC, weaknesses, typing;
