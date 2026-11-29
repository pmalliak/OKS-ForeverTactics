#!/usr/bin/env python3
"""Build Data/Loot.lua (drop chances for every creature) from the CMaNGOS
classic-db world database.

These are Classic 1.12 server values: a good baseline for Forever's old
content, but Forever can differ. The new Forever dungeons have no entries.

Usage:
  git clone --depth 1 https://github.com/cmangos/classic-db
  python tools/build_loot.py classic-db/Full_DB/ClassicDB_*.sql.gz

Output format (kept as strings so the game only parses what you look at):
  ns.Loot.items[itemID] = "<quality digit><item name>"
  ns.Loot.npcs[npcID]   = "itemID,chance[q];itemID,chance[q];..."
  ns.Loot.names[npcID]  = "Mob name" (for /ft loot <name>)
  ns.Loot.spawns[npcID] = "map,x,y,n": one typical spawn (server world
  coordinates, x = north) and how many spawns the mob has in total. The game
  turns it into a zone and map coordinates.
  ns.Loot.vendors[itemID] = "npcID[l];npcID[l];..."  vendors selling the item,
  "l" = limited stock.
  ns.Loot.buy[itemID]     = "price" or "price,count": vendor cost in copper
  (for count items when they come in a stack).
  ns.Loot.other[itemID]   = every other known source, ";"-separated, each a
  letter, an id and a chance: n = mob (drops not in npcs above), w = world
  drop (id is "minlevel-maxlevel"), s = skinned from mob, p = pickpocketed
  from mob, f = fished in area (AreaTable id), o = gathered or looted from
  object, c = inside container item, q = quest reward (chance = count).
  ns.Loot.objects[objID]  = "name|map,x,y;map,x,y|spawns" (up to 3 spots)
  ns.Loot.quests[questID] = "level|side|giverNpcID|title" (side A, H or empty)
  ns.Loot.fishing[areaID] = zone fishing base level: catches start above it,
  no fish get away from base + 95.
  ns.Loot.zoneOf[areaID]  = the zone a smaller fishing area lies in
  chance is the drop percent, "q" marks a quest drop.
"""
import collections
import gzip
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from import_classic_stats import rows  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = (ROOT / "ForeverTactics" / "Data") if (ROOT / "ForeverTactics" / "ForeverTactics_Forever.toc").exists() else (ROOT / "Data")
MAX_PER_NPC = 20   # quest drops always kept on top of this
MAX_DEPTH = 3      # reference tables nested deeper than this are ignored


def forever_maps():
    """Maps that exist in WoW Forever: the two continents and the dungeons in
    data-src (raids, battlegrounds and anything else are left out)."""
    import json
    maps, npcs = {0, 1}, set()
    for f in (ROOT / "data-src").glob("*.json"):
        d = json.loads(f.read_text(encoding="utf-8"))
        inst = d.get("instance", d)
        if inst.get("instanceID"):
            maps.add(int(inst["instanceID"]))
        for n in d.get("npcs", {}) if isinstance(d.get("npcs"), dict) else d.get("npcs", []):
            npcs.add(int(n["id"]) if isinstance(n, dict) else int(n))
    return maps, npcs


def expand(rows_, mult, out, refs, depth=0, fromref=False):
    """Add item -> [chance %, quest, from reference] for one loot table."""
    groups = collections.defaultdict(list)
    for r in rows_:
        groups[int(r["groupid"])].append(r)
    for g, rs in groups.items():
        if g == 0:
            share = None
        else:
            explicit = sum(abs(float(r["ChanceOrQuestChance"])) for r in rs)
            zero = [r for r in rs if float(r["ChanceOrQuestChance"]) == 0]
            share = max(0.0, 100 - explicit) / len(zero) if zero else 0.0
        for r in rs:
            raw = float(r["ChanceOrQuestChance"])
            ch = abs(raw) or (share or 0.0)
            m = int(r["mincountOrRef"])
            if m < 0:
                if depth < MAX_DEPTH:
                    rolls = max(1, int(r["maxcount"]))
                    expand(refs.get(-m, []), mult * ch / 100 * rolls, out, refs, depth + 1, True)
                continue
            e = out.setdefault(int(r["item"]), [0.0, raw < 0, fromref])
            e[0] += mult * ch
            e[2] = e[2] and fromref


def keep(item, quality, v):
    pct, quest, ref = v
    if quest:
        return True
    if quality == 0:          # grey junk: only common, mob specific drops
        return pct >= 5 and not ref
    if ref:                   # shared world drop tables: only notable ones
        return (pct >= 1 and quality >= 2) or (quality >= 3 and pct >= 0.05)
    return pct >= 0.5 or quality >= 3


def fmt(p):
    p = min(p, 100.0)
    if p >= 10:
        s = "%d" % round(p)
    elif p >= 1:
        s = "%.1f" % p
    elif p >= 0.01:
        s = "%.2f" % p
    else:
        s = "%.4f" % p
    return s.rstrip("0").rstrip(".") if "." in s else s


def typical_spawn(spawns):
    """(map, x, y, total) for the middle of the densest group of spawns."""
    by_map = collections.Counter(m for m, _, _ in spawns)
    m = by_map.most_common(1)[0][0]
    pts = [(x, y) for mm, x, y in spawns if mm == m]
    cells = collections.Counter((int(x // 400), int(y // 400)) for x, y in pts)
    cell = cells.most_common(1)[0][0]
    group = [(x, y) for x, y in pts if (int(x // 400), int(y // 400)) == cell]
    xs, ys = sorted(x for x, _ in group), sorted(y for _, y in group)
    mx, my = xs[len(xs) // 2], ys[len(ys) // 2]
    x, y = min(group, key=lambda p: (p[0] - mx) ** 2 + (p[1] - my) ** 2)
    return m, round(x), round(y), len(spawns)


def spots(points, k=3):
    """Up to k typical spawns from different areas, as (map, x, y)."""
    cells = collections.Counter((m, int(x // 1500), int(y // 1500)) for m, x, y in points)
    out = []
    for cell, _ in cells.most_common(k):
        group = [(m, x, y) for m, x, y in points if (m, int(x // 1500), int(y // 1500)) == cell]
        out.append(typical_spawn(group)[:3])
    return out


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main(path):
    opener = gzip.open if path.endswith(".gz") else open
    with opener(path, "rt", encoding="utf-8", errors="replace") as fh:
        sql = fh.read()
    def table(rs):
        d = collections.defaultdict(list)
        for r in rs:
            d[int(r["entry"])].append(r)
        return d

    tmpl = rows(sql, "creature_template", key="Entry")
    clt = rows(sql, "creature_loot_template", key=None)
    rlt = rows(sql, "reference_loot_template", key=None)
    items = rows(sql, "item_template", key="entry")
    vendors = collections.defaultdict(dict)  # item -> {npc: limited}
    vtemplates = table(rows(sql, "npc_vendor_template", key=None))
    for r in rows(sql, "npc_vendor", key=None):
        vendors[int(r["item"])][int(r["entry"])] = int(r["maxcount"]) > 0
    for entry, t in tmpl.items():
        vt = int(t.get("VendorTemplateId") or 0)
        for r in vtemplates.get(vt, []):
            vendors[int(r["item"])][entry] = int(r["maxcount"]) > 0
    maps, journal = forever_maps()
    spawns, elsewhere = collections.defaultdict(list), set()
    for r in rows(sql, "creature", key=None):
        if int(r["map"]) in maps:
            spawns[int(r["id"])].append((int(r["map"]), float(r["position_x"]), float(r["position_y"])))
        else:
            elsewhere.add(int(r["id"]))
    # Only mobs that live in Forever: a spawn on a Forever map, or a journal mob.
    tmpl = {e: t for e, t in tmpl.items() if e in spawns or e in journal}

    loot, refs = table(clt), table(rlt)
    npcs, used = {}, set()
    extra = collections.defaultdict(dict)   # item -> {(kind, id): chance}
    world = collections.defaultdict(list)   # item -> [(npc, chance)] from shared tables
    for entry, t in tmpl.items():
        lid = int(t.get("LootId") or 0)
        if not lid or lid not in loot:
            continue
        out = {}
        expand(loot[lid], 1.0, out, refs)
        kept = []
        for i, v in out.items():
            it = items.get(i)
            if it and keep(i, int(it["Quality"]), v):
                kept.append((i, v))
        keptids = {i for i, _ in kept}
        for i, v in out.items():
            if i in keptids or i not in items:
                continue
            if v[2]:
                world[i].append((entry, v[0]))
            else:
                extra[i][("n", entry)] = v[0]
        if not kept:
            continue
        quest = [x for x in kept if x[1][1]]
        other = sorted((x for x in kept if not x[1][1]), key=lambda x: -x[1][0])[:MAX_PER_NPC]
        lst = sorted(quest + other, key=lambda x: (-x[1][0], x[0]))
        npcs[entry] = ";".join("%d,%s%s" % (i, fmt(v[0]), "q" if v[1] else "") for i, v in lst)
        used.update(i for i, _ in lst)

    # Other sources ----------------------------------------------------------
    def lvl(n):
        t = tmpl[n]
        return int(t["MinLevel"]), int(t["MaxLevel"])

    for i, lst in world.items():
        if len(lst) >= 10:
            lo = min(lvl(n)[0] for n, _ in lst)
            hi = max(lvl(n)[1] for n, _ in lst)
            extra[i][("w", "%d-%d" % (lo, hi))] = max(c for _, c in lst)
        else:
            for n, c in lst:
                extra[i][("n", n)] = c

    def add_table(name, kind, ids):
        """ids: {lootId: [source ids]}; adds kind entries for every item."""
        t = table(rows(sql, name, key=None))
        for lid, srcs in ids.items():
            if lid not in t:
                continue
            out = {}
            expand(t[lid], 1.0, out, refs)
            for i, v in out.items():
                if i in items:
                    for src in srcs:
                        extra[i][(kind, src)] = max(v[0], extra[i].get((kind, src), 0))

    skin, pick = collections.defaultdict(list), collections.defaultdict(list)
    for e, t in tmpl.items():
        if int(t.get("SkinningLootId") or 0):
            skin[int(t["SkinningLootId"])].append(e)
        if int(t.get("PickpocketLootId") or 0):
            pick[int(t["PickpocketLootId"])].append(e)
    add_table("skinning_loot_template", "s", skin)
    add_table("pickpocketing_loot_template", "p", pick)
    # Fishing tables are keyed by area, not map: drop the raid areas by hand.
    raid_areas = {1977, 2717, 2677, 2159, 3428, 3429, 3456, 2597, 3277, 3358}  # ZG, MC, BWL, Ony, AQ40, AQ20, Naxx, AV, WSG, AB
    fish_ids = {int(r["entry"]) for r in rows(sql, "fishing_loot_template", key=None)} - raid_areas
    add_table("fishing_loot_template", "f", {a: [a] for a in fish_ids})

    gobs = rows(sql, "gameobject_template", key="entry")
    gspawns = collections.defaultdict(list)
    for r in rows(sql, "gameobject", key=None):
        if int(r["map"]) in maps:
            gspawns[int(r["id"])].append((int(r["map"]), float(r["position_x"]), float(r["position_y"])))
    glo = collections.defaultdict(list)
    for g, t in gobs.items():
        if int(t["type"]) in (3, 25) and int(t["data1"]) > 0 and gspawns.get(g):
            glo[int(t["data1"])].append(g)
    add_table("gameobject_loot_template", "o", glo)

    cont = {int(r["entry"]) for r in rows(sql, "item_loot_template", key=None)}
    add_table("item_loot_template", "c", {c: [c] for c in cont if c in items})

    races_a, races_h = 1 | 4 | 8 | 64, 2 | 16 | 32 | 128
    givers = {}
    for r in rows(sql, "creature_questrelation", key=None):
        if int(r["id"]) in tmpl and spawns.get(int(r["id"])):
            givers.setdefault(int(r["quest"]), int(r["id"]))
    quests = {}
    for q, t in rows(sql, "quest_template", key="entry").items():
        rewards = [(int(t["RewItemId%d" % k]), int(t["RewItemCount%d" % k])) for k in range(1, 5)]
        rewards += [(int(t["RewChoiceItemId%d" % k]), int(t["RewChoiceItemCount%d" % k])) for k in range(1, 7)]
        rewards = [(i, c) for i, c in rewards if i in items]
        if not rewards or q not in givers:
            continue
        rr = int(t["RequiredRaces"] or 0)
        side = "A" if rr and not rr & races_h else "H" if rr and not rr & races_a else ""
        quests[q] = "%d|%s|%d|%s" % (int(t["QuestLevel"]), side, givers[q], t["Title"])
        for i, c in rewards:
            extra[i][("q", q)] = c

    MAX_KIND = 15
    other, objects = {}, set()
    for i, src in extra.items():
        by_kind = collections.defaultdict(list)
        for (k, sid), c in src.items():
            if k in "nsp" and sid not in tmpl:
                continue
            by_kind[k].append((sid, c))
        parts = []
        for k in "qwnspfoc":
            lst = sorted(by_kind.get(k, []), key=lambda x: -x[1])[:(40 if k == "f" else MAX_KIND)]
            for sid, c in lst:
                if k == "q":
                    parts.append("q%d,%d" % (sid, c))
                elif k == "w":
                    parts.append("w%s,%s" % (sid, fmt(c)))
                else:
                    parts.append("%s%d,%s" % (k, sid, fmt(c)))
                if k == "o":
                    objects.add(sid)
                if k == "c":
                    used.add(sid)
        if parts:
            other[i] = ";".join(parts)
    other_npcs = {int(p[1:].split(",")[0]) for v in other.values() for p in v.split(";") if p[0] in "nsp"}
    quest_npcs = {int(v.split("|")[2]) for v in quests.values()}

    # Vendors: only creatures that exist and items we know.
    vend = {}
    for i, sellers in vendors.items():
        it = items.get(i)
        sellers = {n: lim for n, lim in sellers.items() if n in tmpl and spawns.get(n)}
        if not it or not sellers:
            continue
        vend[i] = sellers
        used.add(i)
    named = set(npcs) | {n for s in vend.values() for n in s} | other_npcs | quest_npcs

    lines = [
        "-- GENERATED by tools/build_loot.py from CMaNGOS classic-db. Do not edit.",
        "local _, ns = ...",
        "local I, N, M, S, V, B, X, O, Q, F, Z = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}",
        "ns.Loot = { items = I, npcs = N, names = M, spawns = S, vendors = V, buy = B,",
        "  other = X, objects = O, quests = Q, fishing = F, zoneOf = Z, source = \"cmangos-classic\" }",
    ]
    for i in sorted(used):
        it = items[i]
        lines.append("I[%d]=%s" % (i, lua_str(str(int(it["Quality"])) + it["name"])))
    for n in sorted(npcs):
        lines.append("N[%d]=%s" % (n, lua_str(npcs[n])))
    for n in sorted(named):
        lines.append("M[%d]=%s" % (n, lua_str(tmpl[n]["Name"])))
    for n in sorted(named):
        if spawns.get(n):
            lines.append('S[%d]="%d,%d,%d,%d"' % ((n,) + typical_spawn(spawns[n])))
    for i in sorted(vend):
        lines.append("V[%d]=%s" % (i, lua_str(";".join("%d%s" % (n, "l" if lim else "") for n, lim in sorted(vend[i].items())))))
        price, count = int(items[i]["BuyPrice"]), int(items[i]["BuyCount"] or 1)
        if price > 0:
            lines.append('B[%d]="%d%s"' % (i, price, ",%d" % count if count > 1 else ""))
    for i in sorted(other):
        lines.append("X[%d]=%s" % (i, lua_str(other[i])))
    for g in sorted(objects):
        sp = ";".join("%d,%d,%d" % x for x in spots(gspawns[g]))
        lines.append("O[%d]=%s" % (g, lua_str("%s|%s|%d" % (gobs[g]["name"], sp, len(gspawns[g])))))
    fish_areas = {int(p[1:].split(",")[0]) for v in other.values() for p in v.split(";") if p[0] == "f"}
    import json
    parents = {int(k): v for k, v in json.loads((ROOT / "data-src" / "area_parents.json").read_text())["parents"].items()}

    def top(a):
        seen = set()
        while a in parents and a not in seen:
            seen.add(a)
            a = parents[a]
        return a

    base = {int(r["entry"]): int(r["skill"]) for r in rows(sql, "skill_fishing_base_level", key=None)}
    for a in sorted(fish_areas):
        z = top(a)
        if z != a:
            lines.append("Z[%d]=%d" % (a, z))
        skill = base.get(a, base.get(z))
        if skill is not None:
            lines.append("F[%d]=%d" % (a, skill))
    used_q = {int(p[1:].split(",")[0]) for v in other.values() for p in v.split(";") if p[0] == "q"}
    for q in sorted(used_q):
        lines.append("Q[%d]=%s" % (q, lua_str(quests[q])))
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "Loot.lua").write_text("\n".join(lines) + "\n", encoding="utf-8")
    size = (OUT / "Loot.lua").stat().st_size
    print(f"Loot.lua: {len(npcs)} creatures, {len(vend)} vendor items, {len(other)} items with other sources, "
          f"{len(objects)} objects, {len(used_q)} quests, {len(used)} items, {size // 1024} KB")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
