-- 01_data_profile.sql
-- Question: what is in the database, and is it complete enough to trust?
-- Always profile before analysing: row counts, coverage and the range of the main measure.
-- Technique: UNION ALL of one-row summaries, scalar subqueries.

SELECT 'Species (one default form each)' AS check_item, COUNT(*) AS value FROM species
UNION ALL SELECT 'Generations covered', COUNT(DISTINCT generation_id) FROM species
UNION ALL SELECT 'Battle types', COUNT(*) FROM types
UNION ALL SELECT 'Dual-type pokemon', COUNT(*) FROM pokemon_types WHERE slot = 2
UNION ALL SELECT 'Single-type pokemon',
          (SELECT COUNT(*) FROM pokemon) - (SELECT COUNT(*) FROM pokemon_types WHERE slot = 2)
UNION ALL SELECT 'Distinct type combinations in use (order ignored)',
          (SELECT COUNT(*) FROM (SELECT DISTINCT MIN(type_id), MAX(type_id)
                                 FROM pokemon_types GROUP BY pokemon_id))
UNION ALL SELECT 'Legendary', SUM(category = 'Legendary') FROM v_pokemon
UNION ALL SELECT 'Mythical',  SUM(category = 'Mythical')  FROM v_pokemon
UNION ALL SELECT 'Fully evolved, regular (main peer group)',
          SUM(category = 'Regular' AND is_fully_evolved = 1) FROM v_pokemon
UNION ALL SELECT 'Stat total: minimum', MIN(stat_total) FROM v_pokemon
UNION ALL SELECT 'Stat total: maximum', MAX(stat_total) FROM v_pokemon
UNION ALL SELECT 'Stat total: average (rounded)', ROUND(AVG(stat_total)) FROM v_pokemon
UNION ALL SELECT 'Missing base stats', COUNT(*) FROM v_pokemon
          WHERE hp IS NULL OR attack IS NULL OR defense IS NULL
             OR sp_attack IS NULL OR sp_defense IS NULL OR speed IS NULL;
