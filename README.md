# Pokémon Roster Analytics in SQL

**What does the data say about 1,025 Pokémon: which types each generation favoured, whether new generations got stronger, which type combinations are safest, and which pokemon are mislabelled as "regular"?**

Ten SQL analyses on a tidy SQLite database built from open PokéAPI data. The dataset is a playful one; the techniques are the ones used on real business data: CTEs, window functions (`ROW_NUMBER`, `RANK`, `LAG`, windowed `AVG`/`SUM`/`COUNT`), self-joins, a recursive CTE, `CASE` segmentation, conditional aggregation, nearest-rank percentiles and z-scores.

> **About the data:** real, public game data from [PokéAPI](https://github.com/PokeAPI/pokeapi) (BSD 3-Clause licence, copy in [`data/raw/LICENSE-PokeAPI.md`](data/raw/LICENSE-PokeAPI.md)), pinned to commit `acf7a9d` and downloaded on 22 December 2026. The raw CSVs are committed in `data/raw/` so results are reproducible. Pokémon and Pokémon character names are trademarks of Nintendo; this is an independent analysis project with no affiliation with Nintendo, Game Freak, The Pokémon Company or PokéAPI, and it uses names and numbers only, no artwork.

---

## The brief

Treat the Pokédex like a product catalogue: 1,025 products, 18 categories (types), 9 release waves (generations). A strategy-guide team wants data-backed answers to six questions:

1. **Category mix:** which types did each generation over- or under-supply?
2. **Power creep:** are newer generations stronger, and if so, why?
3. **Outliers and best picks:** who is unusually strong or weak for their peer group, and what is the best non-legendary pick of each type?
4. **Type profiles:** what is each type built for?
5. **Team building:** which type combinations are safest defensively, and which two attacking types hit the most of the roster?
6. **Labels:** does the source's "legendary" flag capture everything that plays like one?

## Key findings

| # | Finding | Evidence |
|---|---|---|
| 1 | **Power creep is real but comes from one segment.** The median stat total of fully evolved, non-legendary pokemon sat between 465 and 502 for Gens I to VIII, then jumped to 520 in Gen IX. Take out Gen IX's 22 final forms at 570+ (20 Paradox pokémon plus two pseudo-legendaries) and its median is 495, in line with earlier generations. | Query 03 + check below |
| 2 | **A third of the elite are not labelled legendary.** Of the 122 pokemon with a stat total of 570 or more, 41 (33.6%) are flagged "regular" in the source: 11 pseudo-legendaries, Slaking, 9 Ultra Beasts and 20 Paradox pokémon. As a group they average 584, against 594 for legendaries. Any analysis that filters on the legendary flag alone keeps them in the "regular" pool. | Query 10 |
| 3 | **The best non-legendary pick in every type is one of those 41.** 10 types are topped by a 600-total pseudo-legendary, Normal by Slaking (670), and the other 7 by a Paradox pokémon or Ultra Beast. | Query 05 |
| 4 | **Steel is the safest defensive type.** It appears in all 6 of the safest type combinations; Steel / Fairy has only 2 weaknesses against 9 resistances and 2 immunities. Ice appears in 5 of the 7 riskiest; Grass / Ice has 7 weaknesses. | Query 07 |
| 5 | **Ground + Ice is the best two-type attack.** Measured on the real roster, the pair hits 543 of 1,025 pokemon (53.0%) for super-effective damage, and only 7 pokemon take less than normal damage from both. | Query 08 |
| 6 | **Generations had clear category themes.** Poison was 2.7 times its usual share in Gen I (index 270), and Fairy 2.9 times in Gen VI (289), the generation that introduced it. Dragon and Ghost were rare in Gens I and II (index 15 to 31) and common from Gen VI on (116 to 183). | Query 02 |
| 7 | **Evolving roughly doubles a pokemon's stats at the first step.** The average first evolution adds 150 stat points and the second adds 131. The biggest jumps are Magikarp to Gyarados and Feebas to Milotic, both +340 (+170%). | Query 09 |

**What the guide team should do with this**

* Segment "regular" pokemon by stat total, not by the legendary flag, or comparisons will be skewed by the 41 near-legendaries.
* When comparing generations, report the median with and without the 570+ segment, so a change in the mix isn't mistaken for a change across the board.
* For a defensive core, start from Steel; for coverage, start from Ground and Ice.

![Type representation index by generation](images/type_mix_heatmap.png)

![Median stat total by generation](images/stat_total_by_generation.png)

![Best two-type attacking coverage](images/offensive_coverage.png)

![Average stat total by segment](images/legendary_premium.png)

---

## Data model

```mermaid
erDiagram
    generations ||--o{ species : "introduces"
    species ||--o| species : "evolves from"
    species ||--|| pokemon : "default form"
    pokemon ||--o{ pokemon_types : "has 1-2"
    types ||--o{ pokemon_types : "classifies"
    pokemon ||--o{ pokemon_stats : "has 6"
    types ||--o{ type_efficacy : "attacks / defends"
    generations {
        int generation_id PK
        text generation_name
        text region_name
    }
    species {
        int species_id PK
        text species_name
        int generation_id FK
        int evolves_from_species_id FK
        int evolution_chain_id
        int is_baby
        int is_legendary
        int is_mythical
        int capture_rate
    }
    pokemon {
        int pokemon_id PK
        int species_id FK
        real height_m
        real weight_kg
        int base_experience
    }
    pokemon_types {
        int pokemon_id FK
        int type_id FK
        int slot
    }
    pokemon_stats {
        int pokemon_id FK
        text stat_name
        int base_stat
    }
    types {
        int type_id PK
        text type_name
    }
    type_efficacy {
        int attacking_type_id FK
        int defending_type_id FK
        real multiplier
    }
```

A view, `v_pokemon`, pivots the six stats into columns and adds the stat total, both types, a `category` (Regular, Legendary, Mythical) and an `is_fully_evolved` flag. Full DDL: [`sql/00_schema.sql`](sql/00_schema.sql).

**Scope decisions:** one row per species, using its default form (Mega Evolutions, regional variants and other alternate forms are left out, so every species counts once). Types are the current typings, so older pokemon that were later given the Fairy type count as Fairy. Only the 18 battle types are kept. `scripts/build_db.py` runs six data-quality checks and stops if any fail.

## How to run it

Needs Python 3.11 or later (its bundled SQLite has the `sqrt()` and `ceil()` functions used in queries 03 and 04). No database server.

```bash
git clone <this repo>
cd sql-pokemon-roster-analysis
python scripts/build_db.py                      # builds data/pokemon.db from data/raw/ (about 1 second)
python scripts/run_queries.py --update-readme   # runs sql/01-10, writes results/, refreshes the tables below
pip install -r requirements.txt                 # only for the charts
python scripts/make_charts.py                   # writes images/
```

You can also open `data/pokemon.db` in [DB Browser for SQLite](https://sqlitebrowser.org/) or DBeaver and run any `.sql` file directly.

## Query results

Every table below was produced by `scripts/run_queries.py` from the SQL file named in its heading. Each file opens with the question it answers and the technique it uses.

### 01 · Data profile · [`sql/01_data_profile.sql`](sql/01_data_profile.sql)
Row counts, coverage and the range of the main measure, checked before any analysis.
<!-- result:01_data_profile -->
| check_item | value |
|---|---|
| Species (one default form each) | 1,025 |
| Generations covered | 9 |
| Battle types | 18 |
| Dual-type pokemon | 526 |
| Single-type pokemon | 499 |
| Distinct type combinations in use (order ignored) | 154 |
| Legendary | 71 |
| Mythical | 23 |
| Fully evolved, regular (main peer group) | 479 |
| Stat total: minimum | 175 |
| Stat total: maximum | 720 |
| Stat total: average (rounded) | 428 |
| Missing base stats | 0 |
<!-- /result -->

### 02 · Type mix by generation · [`sql/02_type_mix_by_generation.sql`](sql/02_type_mix_by_generation.sql)
Representation index: 100 = the type's usual share, 200 = twice as common, 0 = absent. Windowed totals and a pivot with conditional aggregation.
<!-- result:02_type_mix_by_generation -->
| type_name | overall_share_pct | gen_1 | gen_2 | gen_3 | gen_4 | gen_5 | gen_6 | gen_7 | gen_8 | gen_9 |
|---|---|---|---|---|---|---|---|---|---|---|
| Water | 15 | 141 | 120 | 138 | 87 | 73 | 83 | 98 | 76 | 67 |
| Normal | 12.8 | 114 | 117 | 104 | 124 | 85 | 87 | 107 | 65 | 91 |
| Grass | 12.4 | 75 | 81 | 102 | 106 | 103 | 101 | 119 | 84 | 135 |
| Flying | 10.6 | 118 | 179 | 84 | 123 | 109 | 104 | 85 | 49 | 47 |
| Psychic | 10 | 93 | 100 | 149 | 85 | 97 | 84 | 91 | 94 | 92 |
| Bug | 9 | 89 | 111 | 116 | 94 | 129 | 46 | 139 | 93 | 65 |
| Poison | 8.1 | 270 | 49 | 46 | 92 | 55 | 34 | 98 | 64 | 123 |
| Fire | 7.9 | 101 | 127 | 56 | 59 | 122 | 141 | 115 | 92 | 105 |
| Ground | 7.3 | 127 | 137 | 132 | 128 | 96 | 38 | 62 | 57 | 80 |
| Rock | 7.2 | 101 | 97 | 123 | 91 | 89 | 154 | 79 | 87 | 92 |
| Fighting | 7.1 | 74 | 42 | 73 | 92 | 135 | 78 | 160 | 117 | 129 |
| Dragon | 6.8 | 29 | 15 | 98 | 82 | 94 | 183 | 116 | 168 | 171 |
| Electric | 6.7 | 89 | 119 | 44 | 97 | 105 | 62 | 101 | 139 | 149 |
| Dark | 6.7 | 0 | 89 | 110 | 97 | 152 | 103 | 34 | 155 | 161 |
| Ghost | 6.3 | 31 | 16 | 70 | 118 | 91 | 175 | 143 | 148 | 171 |
| Steel | 6.3 | 21 | 63 | 105 | 147 | 121 | 88 | 143 | 82 | 145 |
| Fairy | 6.2 | 53 | 128 | 59 | 30 | 21 | 289 | 218 | 133 | 120 |
| Ice | 4.7 | 71 | 107 | 95 | 120 | 96 | 119 | 24 | 156 | 125 |
<!-- /result -->

### 03 · Stat total distribution and power creep · [`sql/03_stat_total_distribution.sql`](sql/03_stat_total_distribution.sql)
Fully evolved, non-legendary pokemon. Nearest-rank percentiles from `ROW_NUMBER()` and `COUNT() OVER`, generation-on-generation change with `LAG()`.
<!-- result:03_stat_total_distribution -->
| generation_name | pokemon | mean_total | p25 | median | p75 | p90 | max_total | median_change_vs_prev_gen |
|---|---|---|---|---|---|---|---|---|
| Gen I | 61 | 484.6 | 455 | 490 | 515 | 530 | 600 | – |
| Gen II | 42 | 467.4 | 430 | 480 | 510 | 534 | 600 | -10 |
| Gen III | 62 | 464.8 | 440 | 465 | 490 | 530 | 670 | -15 |
| Gen IV | 54 | 495.6 | 479 | 500 | 525 | 535 | 600 | 35 |
| Gen V | 67 | 493.3 | 480 | 490 | 510 | 528 | 600 | -10 |
| Gen VI | 32 | 497.9 | 474 | 500 | 521 | 534 | 600 | 10 |
| Gen VII | 44 | 496.5 | 476 | 490 | 530 | 570 | 600 | -10 |
| Gen VIII | 49 | 497.4 | 480 | 502 | 510 | 530 | 600 | 12 |
| Gen IX | 68 | 521.9 | 485 | 520 | 570 | 590 | 600 | 18 |
<!-- /result -->

### 04 · Outliers by z-score · [`sql/04_stat_outliers.sql`](sql/04_stat_outliers.sql)
Standard deviation built from windowed averages. Wishiwashi's low score is its default Solo Form; its School Form is an alternate form and is out of scope. Shedinja has 1 HP by design.
<!-- result:04_stat_outliers -->
| tail | species_name | typing | generation_name | stat_total | z_score |
|---|---|---|---|---|---|
| Strongest | Slaking | Normal | Gen III | 670 | 3.41 |
| Strongest | Dragonite | Dragon / Flying | Gen I | 600 | 2.07 |
| Strongest | Tyranitar | Rock / Dark | Gen II | 600 | 2.07 |
| Strongest | Salamence | Dragon / Flying | Gen III | 600 | 2.07 |
| Strongest | Metagross | Steel / Psychic | Gen III | 600 | 2.07 |
| Strongest | Garchomp | Dragon / Ground | Gen IV | 600 | 2.07 |
| Strongest | Hydreigon | Dark / Dragon | Gen V | 600 | 2.07 |
| Strongest | Goodra | Dragon | Gen VI | 600 | 2.07 |
| Strongest | Kommo-o | Dragon / Fighting | Gen VII | 600 | 2.07 |
| Strongest | Dragapult | Dragon / Ghost | Gen VIII | 600 | 2.07 |
| Strongest | Baxcalibur | Dragon / Ice | Gen IX | 600 | 2.07 |
| Strongest | Archaludon | Steel / Dragon | Gen IX | 600 | 2.07 |
| Weakest | Spinda | Normal | Gen III | 360 | -2.51 |
| Weakest | Unown | Psychic | Gen II | 336 | -2.97 |
| Weakest | Delibird | Ice / Flying | Gen II | 330 | -3.09 |
| Weakest | Luvdisc | Water | Gen III | 330 | -3.09 |
| Weakest | Ditto | Normal | Gen I | 288 | -3.89 |
| Weakest | Smeargle | Normal | Gen II | 250 | -4.62 |
| Weakest | Shedinja | Bug / Ghost | Gen III | 236 | -4.88 |
| Weakest | Wishiwashi | Water | Gen VII | 175 | -6.05 |
<!-- /result -->

### 05 · Best non-legendary pick per type · [`sql/05_best_pick_per_type.sql`](sql/05_best_pick_per_type.sql)
Unpivot of the two type slots, `ROW_NUMBER()` per type with tie-breaks, windowed type average.
<!-- result:05_best_pick_per_type -->
| type_name | best_pick | stat_total | runner_up | runner_up_total | type_average | lead_over_average | pokemon_of_type |
|---|---|---|---|---|---|---|---|
| Normal | Slaking | 670 | Ursaluna | 550 | 469 | 201 | 63 |
| Dark | Hydreigon | 600 | Tyranitar | 600 | 503 | 97 | 39 |
| Dragon | Dragapult | 600 | Garchomp | 600 | 546 | 54 | 32 |
| Fighting | Kommo-o | 600 | Iron Valiant | 590 | 508 | 92 | 41 |
| Flying | Salamence | 600 | Dragonite | 600 | 481 | 119 | 56 |
| Ghost | Dragapult | 600 | Flutter Mane | 570 | 495 | 105 | 35 |
| Ground | Garchomp | 600 | Iron Treads | 570 | 501 | 99 | 37 |
| Ice | Baxcalibur | 600 | Iron Bundle | 570 | 504 | 96 | 26 |
| Psychic | Metagross | 600 | Iron Boulder | 590 | 495 | 105 | 46 |
| Rock | Tyranitar | 600 | Iron Boulder | 590 | 505 | 95 | 39 |
| Steel | Archaludon | 600 | Metagross | 600 | 513 | 87 | 35 |
| Electric | Raging Bolt | 590 | Sandy Shocks | 570 | 490 | 100 | 36 |
| Fairy | Iron Valiant | 590 | Flutter Mane | 570 | 490 | 100 | 28 |
| Fire | Gouging Fire | 590 | Iron Moth | 570 | 515 | 75 | 36 |
| Grass | Iron Leaves | 590 | Kartana | 570 | 495 | 95 | 56 |
| Water | Walking Wake | 590 | Iron Bundle | 570 | 488 | 102 | 74 |
| Bug | Pheromosa | 570 | Slither Wing | 570 | 463 | 107 | 47 |
| Poison | Iron Moth | 570 | Nihilego | 570 | 489 | 81 | 37 |
<!-- /result -->

### 06 · What each type is built for · [`sql/06_type_stat_profiles.sql`](sql/06_type_stat_profiles.sql)
Each stat indexed against the all-pokemon average (100 = average). A big spread marks a specialist; a small one, an all-rounder.
<!-- result:06_type_stat_profiles -->
| type_name | strongest_stat | strongest_index | weakest_stat | weakest_index | spread |
|---|---|---|---|---|---|
| Rock | Defense | 136 | Speed | 79 | 56 |
| Steel | Defense | 139 | Speed | 85 | 54 |
| Fighting | Attack | 130 | Sp. Attack | 83 | 46 |
| Fairy | Sp. Defense | 118 | Attack | 80 | 37 |
| Psychic | Sp. Attack | 116 | Attack | 82 | 35 |
| Flying | Speed | 120 | Defense | 87 | 33 |
| Ground | Defense | 116 | Sp. Attack | 84 | 33 |
| Fire | Sp. Attack | 123 | Defense | 94 | 29 |
| Electric | Sp. Attack | 115 | Defense | 87 | 28 |
| Normal | HP | 109 | Defense | 84 | 25 |
| Ghost | Sp. Defense | 110 | HP | 87 | 23 |
| Dark | Attack | 115 | Sp. Defense | 93 | 22 |
| Grass | Sp. Attack | 107 | Speed | 91 | 16 |
| Poison | Speed | 106 | Defense | 90 | 16 |
| Bug | Sp. Defense | 98 | HP | 84 | 14 |
| Dragon | Sp. Attack | 117 | Sp. Defense | 105 | 13 |
| Ice | HP | 108 | Speed | 97 | 11 |
| Water | HP | 104 | Attack | 94 | 9 |
<!-- /result -->

### 07 · Safest and riskiest defensive type combinations · [`sql/07_defensive_type_combos.sql`](sql/07_defensive_type_combos.sql)
Every combination in use, crossed with all 18 attacking types. Net score = resistances + immunities − weaknesses (a 4x weakness counts twice).
<!-- result:07_defensive_type_combos -->
| verdict | typing | pokemon_with_it | weaknesses | four_x_weaknesses | resistances | immunities | net_score |
|---|---|---|---|---|---|---|---|
| Safest | Steel / Fairy | 6 | 2 | 0 | 9 | 2 | 9 |
| Safest | Flying / Steel | 3 | 2 | 0 | 8 | 2 | 8 |
| Safest | Steel / Dragon | 3 | 2 | 0 | 9 | 1 | 8 |
| Safest | Steel | 10 | 3 | 0 | 10 | 1 | 8 |
| Safest | Steel / Electric | 4 | 3 | 1 | 11 | 1 | 8 |
| Safest | Steel / Water | 1 | 3 | 0 | 10 | 1 | 8 |
| Riskiest | Bug / Grass | 6 | 6 | 2 | 5 | 0 | -3 |
| Riskiest | Fighting / Ice | 1 | 6 | 0 | 3 | 0 | -3 |
| Riskiest | Grass / Dragon | 5 | 6 | 1 | 4 | 0 | -3 |
| Riskiest | Ice / Dark | 3 | 6 | 1 | 3 | 1 | -3 |
| Riskiest | Psychic / Ice | 3 | 6 | 0 | 2 | 0 | -4 |
| Riskiest | Rock / Ice | 2 | 6 | 2 | 4 | 0 | -4 |
| Riskiest | Grass / Ice | 2 | 7 | 1 | 4 | 0 | -4 |
<!-- /result -->

### 08 · Best two-type attacking coverage · [`sql/08_offensive_coverage.sql`](sql/08_offensive_coverage.sql)
All 153 pairs of attacking types, scored against the 1,025 real pokemon. "Walled by" = pokemon that resist both attacks.
<!-- result:08_offensive_coverage -->
| rank | attacking_pair | super_effective_on | super_effective_pct | walled_by |
|---|---|---|---|---|
| 1 | Ground + Ice | 543 | 53 | 7 |
| 2 | Flying + Ground | 517 | 50.4 | 12 |
| 3 | Fighting + Ice | 512 | 50 | 45 |
| 4 | Ground + Fire | 493 | 48.1 | 24 |
| 5 | Fighting + Flying | 490 | 47.8 | 14 |
| 6 | Fighting + Rock | 485 | 47.3 | 24 |
| 7 | Ground + Rock | 482 | 47 | 6 |
| 8 | Rock + Ice | 473 | 46.1 | 50 |
| 9 | Ground + Electric | 471 | 46 | 102 |
| 10 | Fire + Electric | 460 | 44.9 | 68 |
<!-- /result -->

### 09 · Biggest stat gains from evolving · [`sql/09_evolution_stat_gains.sql`](sql/09_evolution_stat_gains.sql)
A recursive CTE finds each species' evolution stage; a self-join pairs each pokemon with what it evolved from.
<!-- result:09_evolution_stat_gains -->
| gain_rank | from_pokemon | to_pokemon | step | from_total | to_total | gain | gain_pct | avg_gain_for_step | evolutions_in_step |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Feebas | Milotic | Stage 1 to 2 | 200 | 540 | 340 | 170 | 150 | 363 |
| 1 | Magikarp | Gyarados | Stage 1 to 2 | 200 | 540 | 340 | 170 | 150 | 363 |
| 3 | Meltan | Melmetal | Stage 1 to 2 | 300 | 600 | 300 | 100 | 150 | 363 |
| 3 | Wimpod | Golisopod | Stage 1 to 2 | 230 | 530 | 300 | 130 | 150 | 363 |
| 5 | Noibat | Noivern | Stage 1 to 2 | 245 | 535 | 290 | 118 | 150 | 363 |
| 5 | Snom | Frosmoth | Stage 1 to 2 | 185 | 475 | 290 | 157 | 150 | 363 |
| 7 | Cosmoem | Solgaleo | Stage 2 to 3 | 400 | 680 | 280 | 70 | 131 | 121 |
| 7 | Cosmoem | Lunala | Stage 2 to 3 | 400 | 680 | 280 | 70 | 131 | 121 |
| 9 | Charcadet | Armarouge | Stage 1 to 2 | 255 | 525 | 270 | 106 | 150 | 363 |
| 9 | Charcadet | Ceruledge | Stage 1 to 2 | 255 | 525 | 270 | 106 | 150 | 363 |
<!-- /result -->

### 10 · The legendary premium, and what the flag misses · [`sql/10_legendary_premium.sql`](sql/10_legendary_premium.sql)
`CASE` segmentation; "elite" = a stat total of 570 or more. Capture rate runs from 3 (hardest) to 255 (easiest).
<!-- result:10_legendary_premium -->
| segment | pokemon | avg_stat_total | min_total | max_total | avg_capture_rate | elite_570_plus | share_of_all_elite_pct |
|---|---|---|---|---|---|---|---|
| 1. Mythical | 23 | 586 | 300 | 720 | 10 | 21 | 17.2 |
| 2. Legendary | 71 | 594 | 200 | 690 | 18 | 60 | 49.2 |
| 3. Regular, final form, 570+ | 41 | 584 | 570 | 670 | 32 | 41 | 33.6 |
| 4. Regular, final form, under 570 | 438 | 483 | 175 | 567 | 67 | 0 | 0 |
| 5. Regular, can still evolve | 452 | 326 | 180 | 535 | 145 | 0 | 0 |
<!-- /result -->

---

## Limits of this analysis

* **Base stats only.** Moves, abilities, items and held-item strategies decide real battles and aren't modelled here.
* **Default forms only.** Alternate forms (for example Wishiwashi's School Form or Mega Evolutions) would change some outliers.
* **Labels come from the source.** "Pseudo-legendary", "Ultra Beast" and "Paradox" are not fields in PokéAPI; the breakdown of the 41 near-legendaries in finding 2 comes from reading the names in segment 3 of query 10.

## SQL dialect notes

Written for SQLite. To run elsewhere:

* `SUM(condition)` counts true rows in SQLite and MySQL; in PostgreSQL or SQL Server write `SUM(CASE WHEN condition THEN 1 ELSE 0 END)`.
* Percentiles: PostgreSQL, Oracle and SQL Server have `PERCENTILE_CONT` / `PERCENTILE_DISC`, which can replace the nearest-rank logic in query 03.
* `STDDEV_POP()` exists in most other databases and can replace the hand-built standard deviation in query 04.

## Repository layout

```
data/raw/            PokéAPI CSVs (pinned commit) and their licence
data/pokemon.db      built by scripts/build_db.py (not committed)
sql/00_schema.sql    tables, indexes and the v_pokemon view
sql/01-10_*.sql      one analysis per file
scripts/             build_db.py, run_queries.py, make_charts.py
results/             every query's output as CSV and Markdown
images/              charts used in this README
WALKTHROUGH.md       step-by-step account of how the project was built
```

See [WALKTHROUGH.md](WALKTHROUGH.md) for why each decision was made and how to explain the project in an interview.
