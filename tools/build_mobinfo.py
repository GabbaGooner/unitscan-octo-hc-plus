#!/usr/bin/env python3
"""Build mobinfo.lua (health, damage, abilities) from the OctoWoW database.

Usage: python3 tools/build_mobinfo.py CACHE_DIR

Run build_mobdata.py with the same CACHE_DIR first. Downloads several thousand
pages on the first run, which takes about two hours. Later runs use the cache.
"""
import collections
import html
import pathlib
import re
import statistics
import sys
import time

import build_mobdata as base

ROOT = pathlib.Path(__file__).resolve().parent.parent
TYPES = {1: "Beast", 2: "Dragonkin", 3: "Demon", 4: "Elemental", 5: "Giant", 6: "Undead", 7: "Humanoid",
         9: "Mechanical"}
SAMPLE = 10  # ordinary mobs per level for the comparison
# Mobs that no zone page lists. The Gilneas City dungeon is zone 5208, but the database's page for
# Gilneas City (5180) lists only quests. Ids from pfQuest-turtle; name, class and creature type
# come from each mob's own page, and normal mobs are skipped as everywhere else.
EXTRA_NPCS = [61227, 61263, 61264, 61364, 61365, 61388, 61389, 61390, 61391, 61394, 61417, 61418, 61419,
              61420, 61421, 61422, 61423, 61424, 61425, 61426, 61604, 61605]
# Abilities the database does not list (scripted boss spells), from other sources: NPC id -> ids of
# MANUAL_SPELLS. Their ids are negative so they never clash with database spells. Only what the
# source says: no made-up numbers.
MANUAL_ABILITIES = {61418: [-1]}  # Genn Greymane
MANUAL_SPELLS = {
    -1: ("Fear", "Listed on the Turtle WoW wiki (Genn Greymane tactics) and seen in the game; "
                 "not in the OctoWoW database, so no details.", "", "fear"),
}
CLASSES = {"Normal": 0, "Elite": 1, "Rare Elite": 2, "Boss": 3, "Rare": 4}  # as the zone pages number them

# A heal, a heal over time, or draining health to the caster (Drain Life, Death Coil, Blood Leech).
HEAL_EFFECT = r"\((9|10|67)\) |Aura #(8|53):"
# Effects worth a warning: (tag, pattern in the list of spell effects).
DANGERS = [
    ("stun", r"Aura #12:"), ("fear", r"Aura #7:"), ("silence", r"Aura #27:"), ("charm", r"Aura #(6|2|177):"),
    ("disorient", r"Aura #5:"), ("root", r"Aura #26:"), ("heal", HEAL_EFFECT),
    ("less healing", r"Aura #118:"), ("interrupt", r"\(68\) "), ("drains mana", r"\((8|62)\) |Aura #64:"),
    ("knockback", r"\(98\) "), ("summon", r"\((28|41|42|56|73|74|87|88|89|90|93|97|112)\) Summon"),
    ("polymorph", r"Aura #(56|60):"), ("disarm", r"Aura #67:"),
]
# The mechanic the database lists for a spell.
MECHANICS = {
    "stunned": "stun", "fleeing": "fear", "horrified": "fear", "silenced": "silence",
    "rooted": "root", "charmed": "charm", "polymorphed": "polymorph", "asleep": "sleep", "disarmed": "disarm",
    "shackled": "stun", "banished": "stun", "disoriented": "disorient",
}
# Some spells only show their effect in the text, for example when it comes from a triggered spell.
WORDS = [
    ("stun", r"\bstun"), ("fear", r"\b(fear|flee|run in fear|horrif)"), ("silence", r"\bsilenc"),
    ("polymorph", r"\b(polymorph|sheep|transforms? the enemy)"), ("sleep", r"\b(sleep|asleep)\b"),
    ("root", r"\b(roots?|rooted|immobiliz)"), ("disarm", r"\bdisarm"), ("charm", r"\b(charm|mind control|controls the)"),
    ("heal", r"\bheal(s|ing)?\b(?! (taken|done|received|effects))"), ("poison", r"\bpoison"), ("knockback", r"\bknock(s|ing)? (it|them|the enemy|enemies)? ?back"),
    ("less healing", r"healing (taken|received|done) .{0,20}reduc|reduc.{0,30}healing"),
]
ORDER = [tag for tag, _ in DANGERS] + ["poison", "sleep"]


def number(text):
    # The site puts thousands separators in odd places: "2,77.,112" is 277.112.
    return float(text.replace(",", ""))


def plain(page):
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", page))).strip()


def span(facts, label):
    match = re.search(label + r" ?: ([\d,.]+)(?: - ([\d,.]+))?", facts)
    return (number(match[1]), number(match[2] or match[1])) if match else (0, 0)


def get(cache, name, url):
    for attempt in range(4):
        try:
            return base.fetch(cache, name, url)
        except OSError:
            time.sleep(15 * (attempt + 1))
    raise SystemExit(f"could not download {url}")


def find_mobs(cache):
    """NPC ids to describe, and a sample of ordinary mobs to compare with."""
    listed = set(re.findall(r't\["(.*?)"\]', (ROOT / "zonetargets.lua").read_text()))
    wanted, ordinary = {}, collections.defaultdict(set)
    for path in sorted(cache.glob("zone-*.html")):
        for name, title, low, high, kind, rank, rest, npc in base.ROW.findall(
                path.read_text(encoding="utf-8", errors="replace")):
            name = html.unescape(re.sub(r"\\(.)", r"\1", name)).strip()
            if base.JUNK.search(name) or base.FLIGHT_MASTER.search(title) or "react: [1,1]" in rest:
                continue
            if rank != "0" or name in listed:
                wanted[int(npc)] = (name, base.KINDS.get(int(rank), "dangerous"), TYPES.get(int(kind), ""))
            if (rank == "0" and not title and "react: [-1,-1]" in rest and int(kind) in TYPES
                    and int(high) - int(low) <= 1):
                ordinary[int(high)].add(int(npc))
    for npc in EXTRA_NPCS:
        if npc not in wanted:
            mob = page_identity(get(cache, f"npc-{npc}.html", f"{base.BASE}?npc={npc}"))
            if mob:
                wanted[npc] = mob
    sample = []
    for _level, ids in sorted(ordinary.items()):
        ids = sorted(ids)
        sample += ids[::max(1, len(ids) // SAMPLE)][:SAMPLE]
    return wanted, sample


def page_identity(page):
    """Name, kind and creature type from an NPC page, or None for a normal mob."""
    name = re.search(r"g_pageInfo = \{type: 1, typeId: \d+, name: '((?:[^'\\]|\\.)*)'\}", page)
    rank = CLASSES[re.search(r"Class: ([A-Za-z ]+)<", page)[1].strip()]
    kind = re.search(r"g_initPath\(\[0, ?4, ?(\d+)\]", page)
    if rank == 0:
        return None
    name = html.unescape(re.sub(r"\\(.)", r"\1", name[1])).strip()
    return name, base.KINDS.get(rank, "dangerous"), TYPES.get(int(kind[1]), "") if kind else ""


def parse_npc(page):
    text = plain(page)
    facts = text[text.index("Quick Facts"):].split("This NPC")[0][:900]
    resists = [f"{school} {value}" for school, value in re.findall(r"(\w+) Resistance ?: (-?[\d,]+)", facts)]
    block = re.search(r"id:'abilities'.*?data:\[(.*?)\]\}\)", page, re.S)
    spells = re.findall(r"name: '(?:[^'\\]|\\.)*'.*?id: (\d+)\}", block[1]) if block else []
    return {
        "level": span(facts, "Level"), "health": span(facts, "Health"), "damage": span(facts, "Damage"),
        "armor": span(facts, "Armor")[1], "resists": ", ".join(resists), "spells": [int(s) for s in spells],
    }


def parse_spell(page):
    tooltip = re.search(r'class="tooltip"[^>]*>(.*?)<div style="clear', page, re.S)
    name = re.search(r"<b>(.*?)</b>", tooltip[1], re.S) if tooltip else None
    if not name:
        return None
    description = " ".join(plain(part) for part in re.findall(r'<span class="q">(.*?)</span>', tooltip[1], re.S))
    text = plain(page)
    details = text[text.index("Details on spell"):].split("See also")[0]
    details = re.sub(r"if \(Browser.*", "", details)
    effects = details[details.index("Effect"):] if "Effect" in details else ""
    only_self = "(Self Only)" in details and "Radius" not in effects
    found = {tag for tag, pattern in DANGERS if re.search(pattern, effects)}
    mechanic = re.search(r"Mechanic (\w+)", details)
    if mechanic and mechanic[1] in MECHANICS:
        found.add(MECHANICS[mechanic[1]])
    found |= {tag for tag, pattern in WORDS if re.search(pattern, description, re.I)}
    # "Reduces the effectiveness of healing" (Mortal Strike) is no heal, unless an effect heals too.
    if "less healing" in found and not re.search(HEAL_EFFECT, effects):
        found.discard("heal")
    if "Dispel type Poison" in details:
        found.add("poison")
    if "sleep" in found:
        found.discard("stun")
    if "stun" in found:
        found.discard("disorient")
    if "polymorph" in found:
        found -= {"disorient", "silence"}
    tags = [tag for tag in ORDER if tag in found and not (only_self and tag not in ("heal", "summon"))]
    facts = [re.search(pattern, details) for pattern in (r"Cast time (.+?) Cooldown", r"Cooldown (.+?) Category")]
    cast, cooldown = [match[1] if match else "" for match in facts]
    timing = []
    if cast and not re.match(r"Instant|n/a", cast):
        timing.append("cast " + cast)
    if cooldown and not re.match(r"n/a|0 |none", cooldown, re.I):
        timing.append("cooldown " + cooldown)
    return plain(name[1]), description, ", ".join(timing), ", ".join(tags)


def comparison(cache, sample):
    """Median health and damage of ordinary mobs per level, smoothed over nearby levels."""
    by_level = collections.defaultdict(list)
    for npc in sample:
        mob = parse_npc(get(cache, f"normal-{npc}.html", f"{base.BASE}?npc={npc}"))
        by_level[int(mob["level"][1])].append((mob["health"][1], sum(mob["damage"]) / 2))
    result = {}
    for level in range(1, 64):
        for reach in range(1, 64):
            near = [m for other in range(level - reach, level + reach + 1) for m in by_level.get(other, [])]
            if len(near) >= SAMPLE:
                result[level] = (statistics.median(m[0] for m in near), statistics.median(m[1] for m in near))
                break
    return result


def compact(value):
    return f"{value:.1f}".rstrip("0").rstrip(".")


def main():
    cache = pathlib.Path(sys.argv[1])
    wanted, sample = find_mobs(cache)
    normal = comparison(cache, sample)
    mobs, used = [], set()
    for npc, (name, kind, creature) in sorted(wanted.items()):
        mob = parse_npc(get(cache, f"npc-{npc}.html", f"{base.BASE}?npc={npc}"))
        mob["spells"] += MANUAL_ABILITIES.get(npc, [])
        health, damage = normal[min(63, max(1, int(mob["level"][1])))]
        used.update(mob["spells"])
        mobs.append((npc, name, kind, creature, mob, mob["health"][1] / health, sum(mob["damage"]) / 2 / damage))
    spells = {s: MANUAL_SPELLS[s] if s < 0 else parse_spell(get(cache, f"spell-{s}.html", f"{base.BASE}?spell={s}"))
              for s in sorted(used)}
    q = base.quote
    lines = [
        "-- Generated by tools/build_mobinfo.py from https://octowow.st/db/. Do not edit by hand.",
        f'unitscan_mobinfo_date = "{time.strftime("%B %Y", time.localtime((cache / "locale.js").stat().st_mtime))}"',
        "-- NPC id -> name, type, creature, level, health, damage, armor, health and damage compared to",
        "-- an ordinary mob of that level, resistances, spell ids",
        "unitscan_mobinfo = {",
    ]
    for npc, name, kind, creature, mob, health, damage in mobs:
        pairs = ", ".join(f"{low:.0f}, {high:.0f}" for low, high in (mob["level"], mob["health"], mob["damage"]))
        ids = ", ".join(str(s) for s in mob["spells"] if spells[s])
        lines.append(f'\t[{npc}] = {{ {q(name)}, "{kind}", "{creature}", {pairs}, {mob["armor"]:.0f}, '
                     f'{compact(health)}, {compact(damage)}, {q(mob["resists"])}, {{ {ids} }} }},')
    lines += ["}", "-- spell id -> name, description, timing, dangers", "unitscan_spells = {"]
    for spell, data in spells.items():
        if data:
            lines.append(f"\t[{spell}] = {{ " + ", ".join(q(part) for part in data) + " },")
    lines.append("}")
    (ROOT / "mobinfo.lua").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{len(mobs)} mobs, {len(used)} spells, {sum(not s for s in spells.values())} spells without data")


if __name__ == "__main__":
    main()
