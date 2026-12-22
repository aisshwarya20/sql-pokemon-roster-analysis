# Walkthrough: how this project was built, step by step

This file explains every step behind the project, in the order it was done, so you can rebuild it yourself, change it, and explain any part of it in an interview.

---

## Step 1 · Start from questions, not from the data

Pokémon data is fun, but a portfolio project is judged on whether it looks like analyst work. So the project treats the Pokédex as a **product catalogue**: 1,025 products (species), 18 categories (types) and 9 release waves (generations). Each question is one a category or product analyst would recognise:

| Pokémon question | The business question it stands in for |
|---|---|
| Which types did each generation favour? | Category mix by release: what did each launch over- or under-supply? |
| Are newer generations stronger? | Is a metric drifting over time, and is that real or a change in mix? |
| Who is unusually strong or weak? | Outlier detection against a fair peer group |
| Best pick per type | Top performer per category, with ties handled |
| Safest type combinations, best attacking pair | Risk scoring and coverage (like picking the two channels that reach most customers) |
| Does the legendary flag capture everything? | Are the source system's labels good enough to segment on? |

Every query in `sql/` answers one of these. If a query doesn't answer a question, it doesn't belong.

## Step 2 · Choose a data source you are allowed to use

[PokéAPI](https://github.com/PokeAPI/pokeapi) publishes its whole database as CSV files under the BSD 3-Clause licence, which allows redistribution as long as the copyright notice travels with the data. Decisions:

* **Pin a version.** The files were downloaded from commit `acf7a9d` of the PokéAPI repository (22 December 2026), not from the moving `master` branch, so the numbers can't change under you.
* **Commit the raw files** (`data/raw/`, about 660 KB) with the licence (`LICENSE-PokeAPI.md`). Anyone can rerun the project offline and get identical results.
* **Names and numbers only.** No sprites, artwork or logos, because those are copyrighted. The README says plainly that the project is independent and unaffiliated.

The 12 files used: `pokemon`, `pokemon_species`, `pokemon_species_names`, `pokemon_stats`, `stats`, `pokemon_types`, `types`, `type_names`, `type_efficacy`, `generations`, `regions`, `region_names`.

## Step 3 · Design a tidy schema (`sql/00_schema.sql`)

The raw files are built for an API, not for analysis: names in 11 languages, stats keyed by number, alternate forms mixed in. The schema keeps only what the questions need, one clear grain per table:

| Table | Grain (one row per...) | Why it's needed |
|---|---|---|
| `generations` | generation | release wave, with its main region |
| `types` | battle type | the 18 categories |
| `species` | species | generation, what it evolves from, legendary and mythical flags |
| `pokemon` | species (default form) | the "product" that carries stats and types |
| `pokemon_types` | pokemon x type slot | slot 1 = primary, slot 2 = secondary |
| `pokemon_stats` | pokemon x stat | six rows per pokemon (long format) |
| `type_efficacy` | attacking type x defending type | the 18 x 18 damage chart |

Design decisions worth being able to explain:

* **Species vs pokemon.** The source has 1,351 "pokemon" rows because Mega Evolutions and regional forms are separate rows. Keeping only the default form gives exactly one row per species, so no species is counted twice. The cost (some forms are left out) is written in the README's limits section.
* **Stats stored long, used wide.** Long format (one row per stat) is how the source and most warehouses store measures; the `v_pokemon` view pivots it to one column per stat with `MAX(CASE WHEN ...)`. Being able to go long to wide and back is a core SQL skill.
* **`evolves_from_species_id` is a self-referencing foreign key.** NULL means "first stage". Pikachu (#25) evolves from Pichu (#172), a higher id, so the build script defers the foreign-key check until the end of the load.
* **Multipliers as decimals.** The source stores damage as 0/50/100/200; the build converts to 0/0.5/1/2 so that dual-type damage is a simple product.
* **`CHECK` constraints** on the flags, the type slot, the stat names and the multipliers catch bad rows at load time.

## Step 4 · Load and check the data (`scripts/build_db.py`)

```bash
python scripts/build_db.py
```

The script uses only the standard library. It creates the schema, loads each CSV keeping only English names, the 18 battle types (Stellar, Shadow and "???" are dropped) and default forms, converts height from decimetres to metres and weight from hectograms to kilograms, then runs six data-quality checks:

1. every species has exactly one default pokemon
2. every pokemon has exactly 6 base stats
3. every pokemon has a primary type
4. the type chart is complete (18 x 18 = 324 rows)
5. every "evolves from" points to a real species
6. the view returns one row per species

If any check fails, the script stops with an error. That habit, checking the load before analysing it, is worth mentioning in interviews.

## Step 5 · Build one analysis-ready view (`v_pokemon`)

Most questions need the same joined, pivoted row, so it lives in a view instead of being repeated in every query. It adds:

* the six stats as columns plus `stat_total` (the sum, often called base stat total)
* `primary_type` and `secondary_type` (a `LEFT JOIN`, because half the roster has no second type)
* `category`: Mythical, Legendary or Regular, from a `CASE`
* `is_fully_evolved`: 1 when no other species evolves from this one (`NOT EXISTS`)

**The peer group.** Many queries compare only *fully evolved, regular* pokemon (479 of them). Comparing a first-stage pokemon with a final form, or a regular one with a legendary, would mix different products, like comparing a starter plan with an enterprise plan.

## Step 6 · Profile the data (`01_data_profile.sql`)

A stack of one-row summaries joined with `UNION ALL`. It confirms 1,025 species, 9 generations, 18 types, 526 dual-type and 499 single-type pokemon, 154 type combinations in use (order ignored), and stat totals from 175 to 720 with nothing missing.

## Step 7 · Category mix by generation (`02_type_mix_by_generation.sql`)

1. `type_members`: one row per pokemon per type it has (a dual type counts in both).
2. `counts`: how many of each type per generation.
3. `shares`: the type's share of that generation, and its share of all 1,025, using `SUM(...) OVER (PARTITION BY type_id)` so the overall total sits on every row.
4. **Representation index** = generation share ÷ overall share × 100.
5. The final `SELECT` pivots the nine generations into columns with `MAX(CASE WHEN generation_id = n ...)`.

**Why an index and not a raw count?** Generations have different sizes (Gen V has 156 species, Gen VI has 72), so counts aren't comparable. An index removes size and shows the mix.

**Reading the output:** Poison is 270 in Gen I, Fairy 289 in Gen VI (when it was introduced), and Dark is 0 in Gen I because no Gen I pokemon was ever given the Dark type. Typings are current, so Gen I's Fairy index (53) comes from pokemon that were re-typed later. That is a "know your source" point: the data describes today's catalogue, not the catalogue at launch.

## Step 8 · Distribution and power creep (`03_stat_total_distribution.sql`)

SQLite has no `PERCENTILE_CONT`, so percentiles use the **nearest-rank method**:

1. `ROW_NUMBER() OVER (PARTITION BY generation_id ORDER BY stat_total)` numbers each pokemon within its generation.
2. `COUNT(*) OVER (PARTITION BY generation_id)` puts the group size on every row.
3. The p-th percentile is the value at row `CEIL(p × n)`, picked with `MAX(CASE WHEN rn = ... THEN stat_total END)`.
4. `LAG(median) OVER (ORDER BY generation_id)` gives the change from the previous generation.

**Reading the output:** the median sits between 465 and 502 for Gens I to VIII, then 520 in Gen IX, with the upper quartile at 570.

**Going one step further.** A jump like that begs the question "is everything stronger, or did the mix change?" Query 10 shows 41 "regular" pokemon with a stat total of 570 or more; 22 of them are in Gen IX. Taking those 22 out leaves Gen IX's median at 495, normal for the series. This was checked separately in pandas (see Step 17). The lesson for interviews: when a metric moves, check the mix before you call it a trend.

## Step 9 · Outliers by z-score (`04_stat_outliers.sql`)

A z-score says how many standard deviations a value sits from its group's mean. SQLite has no `STDDEV`, so the query builds it from two windowed averages, using variance = mean of squares − square of the mean:

```sql
AVG(stat_total) OVER ()                    AS mu,
AVG(stat_total * stat_total * 1.0) OVER () AS mean_sq
...
(stat_total - mu) / SQRT(mean_sq - mu * mu) AS z
```

`RANK()` in both directions picks the 8 highest and 8 lowest; ties at 600 bring in more rows, which is the correct behaviour for `RANK`.

**Reading the output:** Slaking (670) is the only regular final form above z = 3. The weak end is a data lesson: Wishiwashi (−6.05) is low because its default form is the Solo Form, and its strong School Form is out of scope. Shedinja has 1 HP by design. An outlier is a reason to look, not automatically a finding.

## Step 10 · Best pick per type (`05_best_pick_per_type.sql`)

1. `by_type` unpivots the two type slots with `UNION ALL`, so a Dragon / Flying pokemon competes in both Dragon and Flying.
2. `ROW_NUMBER() OVER (PARTITION BY type_name ORDER BY stat_total DESC, speed DESC, species_name)` ranks within each type. The extra sort keys are **tie-breakers**: without them, the "best" of two 600s would be random.
3. A self-join of rank 1 to rank 2 puts the runner-up on the same row.
4. `AVG(stat_total) OVER (PARTITION BY type_name)` gives the type average, so the lead over a typical member is visible.

**`ROW_NUMBER` vs `RANK` vs `DENSE_RANK`:** `ROW_NUMBER` always gives one row per position (good for "pick one"); `RANK` lets ties share a place and skips the next (good for "top 8 including ties", as in query 04).

## Step 11 · Type profiles (`06_type_stat_profiles.sql`)

1. Unpivot the type slots, then unpivot the six stats into long format (`type, stat, value`).
2. Index each type's average for each stat against the all-pokemon average for that stat.
3. `ROW_NUMBER()` twice per type: once descending (strongest stat), once ascending (weakest).
4. `spread` = strongest index − weakest index. A big spread means a specialist.

**Reading the output:** Rock and Steel are the clearest specialists (Defense index 136 and 139, Speed 79 and 85). Water is the most balanced (spread 9).

## Step 12 · Defensive type combinations (`07_defensive_type_combos.sql`)

1. `combos`: every type combination that exists, with how many pokemon have it. The lower type id goes first, so Steel / Fairy and Fairy / Steel are counted as one combination.
2. `matchups`: `CROSS JOIN` each combination with all 18 attacking types. The final multiplier is `e1.multiplier * COALESCE(e2.multiplier, 1)`: the `LEFT JOIN` returns NULL for single types and `COALESCE` turns that into "no effect".
3. `scored`: conditional sums count weaknesses, 4x weaknesses, resistances and immunities, and a `CASE` builds the net score.
4. `RANK()` in both directions, with fewer weaknesses breaking ties.

**Reading the output:** Steel is in all 6 safest combinations; Ice is in 5 of the 7 riskiest.

## Step 13 · Two-type attacking coverage (`08_offensive_coverage.sql`)

1. `defender`: every pokemon's damage multiplier from every attacking type, using its real typing.
2. `pairs`: a self-join of `types` with `a.type_id < b.type_id` gives the 153 unique pairs (the `<` stops each pair appearing twice and stops a type pairing with itself).
3. `best_hit`: for each pair and pokemon, the better of the two attacks (`MAX(mult)`).
4. Count how many pokemon take 2x or more, and how many take less than 1x from both.

**Why score against the roster?** Against the 18 types in the abstract, many pairs tie. Weighting by the 1,025 real pokemon is the same idea as measuring a marketing channel by the customers it reaches, not the segments it touches.

## Step 14 · Evolution gains (`09_evolution_stat_gains.sql`)

1. A **recursive CTE** walks each family tree: start with species that evolve from nothing (stage 1), then repeatedly join species whose parent is already in the result (stage + 1).
2. `steps` self-joins each species to its parent and computes the gain.
3. `AVG(gain) OVER (PARTITION BY step)` puts the average gain for that step on every row, and `RANK()` orders the biggest jumps.

**Reading the output:** 363 first-step evolutions add 150 points on average, 121 second-step evolutions add 131. Magikarp to Gyarados and Feebas to Milotic are joint first at +340.

## Step 15 · The legendary premium (`10_legendary_premium.sql`)

A `CASE` builds five segments, including "Regular, final form, 570+". A fixed 570 threshold is used instead of "top 100" because stat totals tie heavily (dozens sit at exactly 570 or 600), so a top-N cut would split ties arbitrarily. `SUM(elite_570_plus) OVER ()` gives each segment's share of all elite pokemon.

**Reading the output:** 41 of the 122 pokemon at 570+ (33.6%) are labelled regular. Reading their names: 11 pseudo-legendaries (fan term for 600-total three-stage families such as Dragonite and Garchomp), Slaking, 9 Ultra Beasts and 20 Paradox pokémon. The source simply doesn't flag the last two groups as legendary. This is the most transferable finding: **check that a system's labels mean what you think before you segment on them.**

## Step 16 · Run everything and make the charts

```bash
python scripts/run_queries.py --update-readme
pip install -r requirements.txt
python scripts/make_charts.py
```

`run_queries.py` runs `sql/01` to `sql/10`, saves each result as CSV and Markdown in `results/`, and pastes the Markdown into the README between the `<!-- result:... -->` markers, so README tables are always real output, never typed by hand.

`make_charts.py` draws four charts from the saved CSVs:

* a **diverging heatmap** of the representation index (orange above 100, blue below, grey at 100)
* a **line with a band** for the median and middle 50% by generation
* a **bar chart** of the top 10 attacking pairs, with the winner highlighted
* a **bar chart** of average stat total by segment, with the 570+ "regular" segment highlighted

Every chart carries a source line. None uses game artwork.

## Step 17 · Check every number

The key figures were recalculated from the raw CSVs in pandas, without SQL, and matched exactly: 526 dual-type pokemon, a peer group of 479, Gen I and Gen IX medians of 490 and 520, Gen IX's median of 495 without its 570+ pokemon, Slaking's z-score of 3.41, Ground + Ice hitting 543 pokemon, Steel / Fairy's net score of 9, and a largest evolution gain of 340 across 484 evolutions. Every number in the README's findings table was checked against `results/`.

---

## How to talk about this project in an interview

A 30-second version:

> "I wanted a dataset everyone knows so the SQL technique is the focus, so I built a relational database from the open PokéAPI data and treated it like a product catalogue. With CTEs and window functions I measured category mix by release, outliers by z-score and top performers per category. The most useful result was about data quality: an apparent jump in stat totals in the latest generation came from a segment of strong pokemon the source doesn't label as legendary. A third of the elite tier is labelled 'regular', so segmenting on that flag alone would skew any comparison."

Questions you should be ready for:

* *Why only default forms?* So each species counts once; alternate forms would double-count and need their own rules.
* *How did you get percentiles without `PERCENTILE_CONT`?* Nearest rank: `ROW_NUMBER` plus `COUNT() OVER`, take row `CEIL(p × n)`.
* *Why a fixed 570 threshold instead of top 100?* Heavy ties at round numbers would make a top-N cut arbitrary.
* *How would you know the power creep isn't real?* Recompute the median without the new segment; it falls back to 495.
* *What would change in PostgreSQL?* `SUM(condition)` becomes `SUM(CASE ...)`, and `PERCENTILE_CONT` and `STDDEV_POP` replace the hand-built versions (see the README's dialect notes).

## Ideas to extend it yourself

1. Add `abilities.csv` and `pokemon_abilities.csv` from the same PokéAPI commit and find abilities that only one type ever gets.
2. Bring in alternate forms as a separate table and see how Mega Evolutions change query 04's outliers.
3. Extend query 08 to the best *three* attacking types (a three-way self-join with `a < b < c`) and check how much a third type adds.
