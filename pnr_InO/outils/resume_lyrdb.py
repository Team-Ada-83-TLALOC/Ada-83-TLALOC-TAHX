#!/usr/bin/env python3
"""Resume d'un rapport DRC de KLayout (.lyrdb) : violations par regle, et ou.

Usage : resume_lyrdb.py rapport.lyrdb [autres.lyrdb ...] [--exemples 3] [--case 400]

Pour chaque regle (categorie) : nombre de violations, emprise, quelques exemples
(centre et taille en um), et une carte grossiere de la puce (cases de --case um,
chiffre = nombre de violations de la case, plafonne a 9) pour les regles les plus
frequentes. Lit les valeurs polygon / box / edge / edge-pair du rapport.
"""
import argparse, collections, math, os, re, sys

ap = argparse.ArgumentParser()
ap.add_argument("rapports", nargs="+")
ap.add_argument("--exemples", type=int, default=3)
ap.add_argument("--case", type=float, default=400.0)
ap.add_argument("--cartes", type=int, default=4, help="cartes pour les N regles les plus frequentes")
a = ap.parse_args()

re_item = re.compile(r"<item>(.*?)</item>", re.S)
re_cat = re.compile(r"<category>'?([^<']*)'?</category>")
re_val = re.compile(r"<value>(.*?)</value>", re.S)
re_pt = re.compile(r"(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)")
re_desc = re.compile(r"<category>\s*<name>'?([^<']*)'?</name>\s*<description>'?([^<']*)'?</description>", re.S)

viol = collections.defaultdict(list)   # regle -> [(x1, y1, x2, y2)]
desc = {}
for f in a.rapports:
    if not os.path.isfile(f):
        sys.exit(f"rapport introuvable : {f}")
    t = open(f, errors="replace").read()
    for m in re_desc.finditer(t):
        desc[m.group(1)] = m.group(2).strip()
    for it in re_item.findall(t):
        c = re_cat.search(it)
        if not c:
            continue
        pts = [(float(x), float(y)) for v in re_val.findall(it) if not v.lstrip().startswith("text")
               for x, y in re_pt.findall(v)]
        if pts:
            xs, ys = [p[0] for p in pts], [p[1] for p in pts]
            viol[c.group(1)].append((min(xs), min(ys), max(xs), max(ys)))
        else:
            viol[c.group(1)].append(None)

total = sum(len(v) for v in viol.values())
print(f"{total} violations, {len(viol)} regles ({', '.join(os.path.basename(f) for f in a.rapports)})")
if not total:
    sys.exit(0)
tout = [b for v in viol.values() for b in v if b]
X0, Y0 = min(b[0] for b in tout), min(b[1] for b in tout)
X1, Y1 = max(b[2] for b in tout), max(b[3] for b in tout)

ordre = sorted(viol, key=lambda r: -len(viol[r]))
for r in ordre:
    v = [b for b in viol[r] if b]
    d = desc.get(r, "")
    print(f"\n{len(viol[r]):7d}  {r}" + (f"  : {d[:110]}" if d else ""))
    if v:
        print(f"         emprise {min(b[0] for b in v):.1f},{min(b[1] for b in v):.1f} - "
              f"{max(b[2] for b in v):.1f},{max(b[3] for b in v):.1f}")
        for b in v[:a.exemples]:
            print(f"         ex. ({(b[0] + b[2]) / 2:.2f}, {(b[1] + b[3]) / 2:.2f})  "
                  f"{b[2] - b[0]:.2f} x {b[3] - b[1]:.2f}")

nx = max(1, math.ceil((X1 - X0) / a.case))
ny = max(1, math.ceil((Y1 - Y0) / a.case))
for r in ordre[:a.cartes]:
    v = [b for b in viol[r] if b]
    if not v:
        continue
    n = collections.Counter((min(nx - 1, int(((b[0] + b[2]) / 2 - X0) / a.case)),
                             min(ny - 1, int(((b[1] + b[3]) / 2 - Y0) / a.case))) for b in v)
    print(f"\n== {r} : carte ({X0:.0f},{Y0:.0f} - {X1:.0f},{Y1:.0f}, cases de {a.case:g} um)")
    for j in range(ny - 1, -1, -1):
        print("   |" + "".join(str(min(9, n[(i, j)])) if n[(i, j)] else "." for i in range(nx)) + "|")
