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
    else:
        s = "%.2f" % p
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
        if not kept:
            continue
        quest = [x for x in kept if x[1][1]]
        other = sorted((x for x in kept if not x[1][1]), key=lambda x: -x[1][0])[:MAX_PER_NPC]
        lst = sorted(quest + other, key=lambda x: (-x[1][0], x[0]))
        npcs[entry] = ";".join("%d,%s%s" % (i, fmt(v[0]), "q" if v[1] else "") for i, v in lst)
        used.update(i for i, _ in lst)

    # Vendors: only creatures that exist and items we know.
    vend = {}
    for i, sellers in vendors.items():
        it = items.get(i)
        sellers = {n: lim for n, lim in sellers.items() if n in tmpl and spawns.get(n)}
        if not it or not sellers:
            continue
        vend[i] = sellers
        used.add(i)
    named = set(npcs) | {n for s in vend.values() for n in s}

    lines = [
        "-- GENERATED by tools/build_loot.py from CMaNGOS classic-db. Do not edit.",
        "local _, ns = ...",
        "local I, N, M, S, V, B = {}, {}, {}, {}, {}, {}",
        "ns.Loot = { items = I, npcs = N, names = M, spawns = S, vendors = V, buy = B, source = \"cmangos-classic\" }",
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
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "Loot.lua").write_text("\n".join(lines) + "\n", encoding="utf-8")
    size = (OUT / "Loot.lua").stat().st_size
    print(f"Loot.lua: {len(npcs)} creatures, {len(vend)} vendor items, {len(used)} items, {size // 1024} KB")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
