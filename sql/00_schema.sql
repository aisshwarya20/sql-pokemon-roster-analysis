-- 00_schema.sql
-- Tidy relational schema for the Pokémon roster database (SQLite).
-- scripts/build_db.py runs this file, then loads data/raw/*.csv into it.
--
-- Grain of each table:
--   generations    one row per game generation (I to IX)
--   types          one row per battle type (the 18 standard types only)
--   species        one row per species (1,025 rows): who it is, when it arrived, what it evolves from
--   pokemon        one row per species, default form only (alternate forms such as Mega or
--                  regional variants are left out so every species counts once)
--   pokemon_types  one row per pokemon per type slot (slot 1 = primary, slot 2 = secondary)
--   pokemon_stats  one row per pokemon per base stat (long format: 6 rows per pokemon)
--   type_efficacy  one row per attacking type x defending type, with the damage multiplier

DROP VIEW  IF EXISTS v_pokemon;
DROP TABLE IF EXISTS type_efficacy;
DROP TABLE IF EXISTS pokemon_stats;
DROP TABLE IF EXISTS pokemon_types;
DROP TABLE IF EXISTS pokemon;
DROP TABLE IF EXISTS species;
DROP TABLE IF EXISTS types;
DROP TABLE IF EXISTS generations;

CREATE TABLE generations (
    generation_id   INTEGER PRIMARY KEY,
    generation_name TEXT NOT NULL,          -- 'Gen I' ... 'Gen IX'
    region_name     TEXT NOT NULL           -- main region introduced in that generation
);

CREATE TABLE types (
    type_id   INTEGER PRIMARY KEY,
    type_name TEXT NOT NULL UNIQUE
);

CREATE TABLE species (
    species_id              INTEGER PRIMARY KEY,
    species_name            TEXT NOT NULL,
    generation_id           INTEGER NOT NULL REFERENCES generations(generation_id),
    evolves_from_species_id INTEGER REFERENCES species(species_id),   -- NULL = first stage
    evolution_chain_id      INTEGER NOT NULL,
    is_baby                 INTEGER NOT NULL CHECK (is_baby IN (0, 1)),
    is_legendary            INTEGER NOT NULL CHECK (is_legendary IN (0, 1)),
    is_mythical             INTEGER NOT NULL CHECK (is_mythical IN (0, 1)),
    capture_rate            INTEGER NOT NULL           -- 3 (hardest) to 255 (easiest)
);

CREATE TABLE pokemon (
    pokemon_id      INTEGER PRIMARY KEY,
    species_id      INTEGER NOT NULL UNIQUE REFERENCES species(species_id),
    height_m        REAL NOT NULL,
    weight_kg       REAL NOT NULL,
    base_experience INTEGER                              -- NULL for a few recent species
);

CREATE TABLE pokemon_types (
    pokemon_id INTEGER NOT NULL REFERENCES pokemon(pokemon_id),
    type_id    INTEGER NOT NULL REFERENCES types(type_id),
    slot       INTEGER NOT NULL CHECK (slot IN (1, 2)),
    PRIMARY KEY (pokemon_id, slot)
);

CREATE TABLE pokemon_stats (
    pokemon_id INTEGER NOT NULL REFERENCES pokemon(pokemon_id),
    stat_name  TEXT NOT NULL CHECK (stat_name IN
               ('hp', 'attack', 'defense', 'special_attack', 'special_defense', 'speed')),
    base_stat  INTEGER NOT NULL,
    PRIMARY KEY (pokemon_id, stat_name)
);

CREATE TABLE type_efficacy (
    attacking_type_id INTEGER NOT NULL REFERENCES types(type_id),
    defending_type_id INTEGER NOT NULL REFERENCES types(type_id),
    multiplier        REAL NOT NULL CHECK (multiplier IN (0, 0.5, 1, 2)),
    PRIMARY KEY (attacking_type_id, defending_type_id)
);

CREATE INDEX idx_species_generation   ON species(generation_id);
CREATE INDEX idx_species_evolves_from ON species(evolves_from_species_id);
CREATE INDEX idx_pokemon_types_type   ON pokemon_types(type_id);

-- One wide, analysis-ready row per pokemon. Most queries start here.
-- Pivoting the long stats table with MAX(CASE ...) is the classic "long to wide" pattern.
CREATE VIEW v_pokemon AS
WITH wide_stats AS (
    SELECT pokemon_id,
           MAX(CASE WHEN stat_name = 'hp'              THEN base_stat END) AS hp,
           MAX(CASE WHEN stat_name = 'attack'          THEN base_stat END) AS attack,
           MAX(CASE WHEN stat_name = 'defense'         THEN base_stat END) AS defense,
           MAX(CASE WHEN stat_name = 'special_attack'  THEN base_stat END) AS sp_attack,
           MAX(CASE WHEN stat_name = 'special_defense' THEN base_stat END) AS sp_defense,
           MAX(CASE WHEN stat_name = 'speed'           THEN base_stat END) AS speed,
           SUM(base_stat)                                                  AS stat_total
    FROM pokemon_stats
    GROUP BY pokemon_id
)
SELECT p.pokemon_id,
       s.species_id,
       s.species_name,
       s.generation_id,
       g.generation_name,
       t1.type_name AS primary_type,
       t2.type_name AS secondary_type,             -- NULL for single-type pokemon
       CASE WHEN s.is_mythical  = 1 THEN 'Mythical'
            WHEN s.is_legendary = 1 THEN 'Legendary'
            ELSE 'Regular' END AS category,
       -- fully evolved = no other species evolves from this one
       CASE WHEN NOT EXISTS (SELECT 1 FROM species nxt
                             WHERE nxt.evolves_from_species_id = s.species_id)
            THEN 1 ELSE 0 END AS is_fully_evolved,
       s.capture_rate,
       p.height_m,
       p.weight_kg,
       w.hp, w.attack, w.defense, w.sp_attack, w.sp_defense, w.speed, w.stat_total
FROM pokemon p
JOIN species      s  ON s.species_id = p.species_id
JOIN generations  g  ON g.generation_id = s.generation_id
JOIN wide_stats   w  ON w.pokemon_id = p.pokemon_id
JOIN pokemon_types pt1 ON pt1.pokemon_id = p.pokemon_id AND pt1.slot = 1
JOIN types        t1 ON t1.type_id = pt1.type_id
LEFT JOIN pokemon_types pt2 ON pt2.pokemon_id = p.pokemon_id AND pt2.slot = 2
LEFT JOIN types        t2 ON t2.type_id = pt2.type_id;
