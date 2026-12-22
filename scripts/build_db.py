"""
Build data/pokemon.db from the PokéAPI CSV files in data/raw/.

Steps:
  1. create the tables and view in sql/00_schema.sql
  2. load each raw CSV, keeping only the rows and columns the analysis needs
     (English names, the 18 battle types, default forms only)
  3. run data-quality checks and stop loudly if any fail

Standard library only.

Usage:
  python scripts/build_db.py
"""

from __future__ import annotations

import csv
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw"
DB = ROOT / "data" / "pokemon.db"
ENGLISH = "9"          # PokéAPI's language id for English
ROMAN = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"]
STAT_NAMES = {"1": "hp", "2": "attack", "3": "defense",
              "4": "special_attack", "5": "special_defense", "6": "speed"}


def read(name: str) -> list[dict]:
    with open(RAW / f"{name}.csv", newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def none_if_blank(v: str):
    return int(v) if v not in ("", None) else None


def main() -> None:
    if DB.exists():
        DB.unlink()
    con = sqlite3.connect(DB)
    con.execute("PRAGMA foreign_keys = ON")
    con.executescript((ROOT / "sql" / "00_schema.sql").read_text())

    # generations: 'generation-iv' -> 'Gen IV', plus its main region's English name
    region_en = {r["region_id"]: r["name"] for r in read("region_names")
                 if r["local_language_id"] == ENGLISH}
    con.executemany("INSERT INTO generations VALUES (?, ?, ?)", [
        (int(g["id"]), f"Gen {ROMAN[int(g['id'])]}", region_en[g["main_region_id"]])
        for g in read("generations")])

    # types: keep the 18 standard battle types (ids 1-18); drop Stellar, ??? and Shadow
    type_en = {t["type_id"]: t["name"] for t in read("type_names")
               if t["local_language_id"] == ENGLISH}
    battle_types = {t["id"] for t in read("types") if int(t["id"]) <= 18}
    con.executemany("INSERT INTO types VALUES (?, ?)",
                    [(int(i), type_en[i]) for i in sorted(battle_types, key=int)])

    # species: English display name from pokemon_species_names
    species_en = {r["pokemon_species_id"]: r["name"] for r in read("pokemon_species_names")
                  if r["local_language_id"] == ENGLISH}
    species_rows = sorted(read("pokemon_species"), key=lambda r: int(r["id"]))
    # Some species evolve from a species with a higher id (Pikachu, #25, evolves from
    # Pichu, #172), so the self-referencing foreign key is checked at commit, not per row.
    con.execute("PRAGMA defer_foreign_keys = ON")
    con.executemany("INSERT INTO species VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", [
        (int(s["id"]), species_en[s["id"]], int(s["generation_id"]),
         none_if_blank(s["evolves_from_species_id"]), int(s["evolution_chain_id"]),
         int(s["is_baby"]), int(s["is_legendary"]), int(s["is_mythical"]),
         int(s["capture_rate"]))
        for s in species_rows])

    # pokemon: default form only. Height is stored in decimetres, weight in hectograms.
    defaults = [p for p in read("pokemon") if p["is_default"] == "1"]
    con.executemany("INSERT INTO pokemon VALUES (?, ?, ?, ?, ?)", [
        (int(p["id"]), int(p["species_id"]), int(p["height"]) / 10, int(p["weight"]) / 10,
         none_if_blank(p["base_experience"]))
        for p in defaults])
    keep = {p["id"] for p in defaults}

    con.executemany("INSERT INTO pokemon_types VALUES (?, ?, ?)", [
        (int(r["pokemon_id"]), int(r["type_id"]), int(r["slot"]))
        for r in read("pokemon_types") if r["pokemon_id"] in keep])

    con.executemany("INSERT INTO pokemon_stats VALUES (?, ?, ?)", [
        (int(r["pokemon_id"]), STAT_NAMES[r["stat_id"]], int(r["base_stat"]))
        for r in read("pokemon_stats")
        if r["pokemon_id"] in keep and r["stat_id"] in STAT_NAMES])

    # damage_factor is stored as a percentage (0, 50, 100, 200)
    con.executemany("INSERT INTO type_efficacy VALUES (?, ?, ?)", [
        (int(r["damage_type_id"]), int(r["target_type_id"]), int(r["damage_factor"]) / 100)
        for r in read("type_efficacy")
        if r["damage_type_id"] in battle_types and r["target_type_id"] in battle_types])
    con.commit()

    # Data-quality checks: each must return 0 problem rows
    checks = {
        "every species has exactly one default pokemon":
            "SELECT COUNT(*) FROM species s LEFT JOIN pokemon p USING (species_id) "
            "WHERE p.pokemon_id IS NULL",
        "every pokemon has exactly 6 base stats":
            "SELECT COUNT(*) FROM (SELECT pokemon_id FROM pokemon_stats "
            "GROUP BY pokemon_id HAVING COUNT(*) <> 6)",
        "every pokemon has a primary type":
            "SELECT COUNT(*) FROM pokemon p WHERE NOT EXISTS "
            "(SELECT 1 FROM pokemon_types t WHERE t.pokemon_id = p.pokemon_id AND t.slot = 1)",
        "type chart is complete (18 x 18)":
            "SELECT 324 - COUNT(*) FROM type_efficacy",
        "every pre-evolution exists":
            "SELECT COUNT(*) FROM species s WHERE s.evolves_from_species_id IS NOT NULL "
            "AND s.evolves_from_species_id NOT IN (SELECT species_id FROM species)",
        "view has one row per species":
            "SELECT (SELECT COUNT(*) FROM species) - (SELECT COUNT(*) FROM v_pokemon)",
    }
    failed = False
    for label, sql in checks.items():
        bad = con.execute(sql).fetchone()[0]
        print(f"{'OK  ' if bad == 0 else 'FAIL'} {label}" + ("" if bad == 0 else f" ({bad})"))
        failed |= bad != 0
    n = con.execute("SELECT COUNT(*) FROM v_pokemon").fetchone()[0]
    con.close()
    if failed:
        sys.exit("data-quality checks failed")
    print(f"\nBuilt {DB.relative_to(ROOT)} with {n:,} pokemon")


if __name__ == "__main__":
    main()
