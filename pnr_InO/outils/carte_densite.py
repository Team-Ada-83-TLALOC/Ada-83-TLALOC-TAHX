#!/usr/bin/env python3
"""Carte des fenetres de densite en defaut (rapport KLayout density.klayout.lyrdb).

Usage : carte_densite.py rapport.lyrdb [--config config_puce_v11h.yaml] [--case 200]

Le jeu de regles IHP (density.drc) controle chaque couche sur des fenetres de
800 x 800 um decalees de 400 um (regles MxFil.h / MxFil.k) et sur toute la puce
(Mx.j / Mx.k). Pour chaque regle en defaut, l'outil donne le nombre de fenetres,
la couverture la plus basse, puis une carte grossiere (cases de --case um) ou
chaque case porte le dizieme de la plus basse couverture des fenetres en defaut
qui la contiennent ('1' = 10 a 20 %, '.' = aucune fenetre en defaut).

Avec --config (YAML LibreLane de la puce), les macros (cle MACROS : LEF et
instances) sont reportees sur une carte de meme maille (une lettre par macro),
et chaque fenetre en defaut recoit la part de sa surface couverte par des macros :
on voit si le manque de metal est dans les macros ou entre elles.
"""
import argparse, collections, html, math, os, re, sys

ap = argparse.ArgumentParser()
ap.add_argument("rapport")
ap.add_argument("--config", help="YAML LibreLane de la puce (macros)")
ap.add_argument("--case", type=float, default=200.0)
ap.add_argument("--liste", type=int, default=12, help="fenetres listees par regle")
a = ap.parse_args()

if not os.path.isfile(a.rapport):
    sys.exit(f"rapport introuvable : {a.rapport}")
txt = open(a.rapport, errors="replace").read()

re_box = re.compile(r"window_bbox_um\s*:\s*\(([-\d.]+),([-\d.]+)\)\s*-\s*\(([-\d.]+),([-\d.]+)\)")
re_ratio = re.compile(r"ratio_percent\s*:\s*([-\d.]+)")
re_lim = re.compile(r"limit_percent\s*:\s*([-\d.]+)\s*\((\w+)\)")
re_chip = re.compile(r"chip_bbox_um\s*:\s*\(([-\d.]+),([-\d.]+)\)\s*-\s*\(([-\d.]+),([-\d.]+)\)")

fen = collections.defaultdict(list)     # regle -> [(x1,y1,x2,y2,ratio)]
glob_ = {}                              # regle -> (ratio, limite)
lim = {}
puce = None
for it in re.findall(r"<item>(.*?)</item>", txt, re.S):
    c = re.search(r"<category>'?([^<']*)'?</category>", it)
    if not c:
        continue
    regle = c.group(1)
    corps = html.unescape(it)
    r = re_ratio.search(corps)
    l = re_lim.search(corps)
    if l:
        lim[regle] = (float(l.group(1)), l.group(2))
    b = re_box.search(corps)
    if b and r:
        fen[regle].append(tuple(map(float, b.groups())) + (float(r.group(1)),))
        continue
    ch = re_chip.search(corps)
    if ch and r:
        puce = tuple(map(float, ch.groups()))
        glob_[regle] = float(r.group(1))

if not fen and not glob_:
    sys.exit("aucune violation de densite lisible dans le rapport")

# ---- macros (optionnel) ----
macros = []                              # (nom, lettre, x1, y1, x2, y2)
if a.config:
    try:
        import yaml
    except ImportError:
        sys.exit("--config demande le module yaml (lancer dans le shell nix de LibreLane)")
    cfg = yaml.safe_load(open(a.config))
    base = os.path.dirname(os.path.abspath(a.config))
    lettres = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    for i, (m, d) in enumerate(sorted((cfg.get("MACROS") or {}).items())):
        lefs = d.get("lef") or []
        lef = lefs[0] if isinstance(lefs, list) and lefs else lefs
        lef = os.path.join(base, lef[5:]) if isinstance(lef, str) and lef.startswith("dir::") else lef
        try:
            s = re.search(r"SIZE\s+([\d.]+)\s+BY\s+([\d.]+)", open(lef).read())
            w, h = float(s.group(1)), float(s.group(2))
        except Exception as e:
            print(f"   {m} : taille illisible dans {lef} ({e})")
            continue
        for inst, p in (d.get("instances") or {}).items():
            x, y = p["location"]
            o = str(p.get("orientation", "N")).upper()
            ww, hh = (h, w) if o in ("E", "W", "FE", "FW") else (w, h)
            macros.append((m, lettres[i % 26], x, y, x + ww, y + hh))
    if puce is None and cfg.get("DIE_AREA"):
        puce = tuple(map(float, cfg["DIE_AREA"]))


def inter(b, m):
    w = min(b[2], m[4]) - max(b[0], m[2])
    h = min(b[3], m[5]) - max(b[1], m[3])
    return w * h if w > 0 and h > 0 else 0.0


def part_macros(b):
    s = (b[2] - b[0]) * (b[3] - b[1])
    return sum(inter(b, m) for m in macros) / s if s > 0 else 0.0


# ---- emprise ----
if puce is None:
    tout = [f for v in fen.values() for f in v]
    puce = (min(f[0] for f in tout), min(f[1] for f in tout), max(f[2] for f in tout), max(f[3] for f in tout))
X0, Y0, X1, Y1 = puce
nx = max(1, math.ceil((X1 - X0) / a.case))
ny = max(1, math.ceil((Y1 - Y0) / a.case))

print(f"Emprise {X0:g},{Y0:g} - {X1:g},{Y1:g} um ; cases de {a.case:g} um ({nx} x {ny})")
for regle, r in sorted(glob_.items()):
    l = lim.get(regle, ("?", ""))
    print(f"{regle:10s} global : {r:.2f} % (limite {l[0]} % {l[1]})")

if macros:
    surf = (X1 - X0) * (Y1 - Y0)
    cm = part_macros((X0, Y0, X1, Y1, 0))
    print(f"Macros : {len(macros)} instances, {100 * cm:.1f} % de la puce")
    for m in macros:
        print(f"   {m[1]} {m[0]:20s} {m[2]:8.1f},{m[3]:8.1f} - {m[4]:8.1f},{m[5]:8.1f}")


def carte(fn):
    lignes = []
    for j in range(ny - 1, -1, -1):
        y = Y0 + (j + 0.5) * a.case
        l = []
        for i in range(nx):
            x = X0 + (i + 0.5) * a.case
            l.append(fn(x, y))
        lignes.append("   |" + "".join(l) + "|")
    return "\n".join(lignes)


for regle in sorted(fen):
    v = fen[regle]
    l = lim.get(regle, ("?", ""))
    rmin = min(f[4] for f in v)
    print(f"\n== {regle} : {len(v)} fenetres en defaut, couverture min {rmin:.2f} % (limite {l[0]} % {l[1]})")
    if macros:
        parts = [part_macros(f) for f in v]
        print(f"   part moyenne couverte par des macros : {100 * sum(parts) / len(parts):.1f} %"
              f" ; fenetres a plus de 50 % sur macros : {sum(p > 0.5 for p in parts)}")
    for f in sorted(v, key=lambda f: f[4])[:a.liste]:
        pm = f"  macros {100 * part_macros(f):5.1f} %" if macros else ""
        print(f"   {f[0]:7.0f},{f[1]:7.0f} - {f[2]:7.0f},{f[3]:7.0f}  {f[4]:6.2f} %{pm}")

    def car(x, y, v=v):
        rs = [f[4] for f in v if f[0] <= x <= f[2] and f[1] <= y <= f[3]]
        return str(min(9, int(min(rs) // 10))) if rs else "."
    print(carte(car))

if macros:
    print("\n== macros (meme maille)")

    def carm(x, y):
        for m in macros:
            if m[2] <= x <= m[4] and m[3] <= y <= m[5]:
                return m[1]
        return "."
    print(carte(carm))
