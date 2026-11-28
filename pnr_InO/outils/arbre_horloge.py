#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
# SPDX-License-Identifier: GPL-3.0-or-later
"""Geometrie de l'arbre d'horloge de la puce : ou vont les tampons, les macros, les registres.

Usage (OpenROAD) :
  openroad -python -exit pnr_InO/outils/arbre_horloge.py -- <run>/<etape>/tahx_puce.odb \
      [--racine p_clk/p2c] [--long 800]

Parcourt l'arbre depuis la broche --racine (sortie du plot d'horloge) : les tampons et
inverseurs (une entree, une sortie, pas de bascule) sont traverses ; les feuilles sont
les broches d'horloge des macros et des registres. Pour chaque feuille : nombre de
tampons depuis la racine et longueur de Manhattan du chemin (somme des distances entre
etages successifs, en um : une estimation de fil, pas un retard).
Ecrit :
  - par macro : etages et longueur ; le debut du chemin vers la premiere macro (noms,
    positions, distance au precedent) ;
  - registres : nombre, etages et longueur (min, mediane, 90e centile, max), enveloppe
    (10e - 90e centiles) ; les registres les plus loin et le debut du chemin vers le
    plus loin ;
  - les nets de l'arbre dont l'enveloppe des broches depasse --long um (pilote,
    nombre de charges, demi-perimetre) : fils longs sans tampon.
Utile pour comparer l'arbre des macros (delaybuf_*, clkbuf_*_s_clk_i) et celui des
registres (clkbuf_regs_*) : la STA donne les retards, cet outil dit pourquoi.
Marche sur l'ODB de la CTS ou d'une etape suivante.
"""
import os
import statistics
import sys

import odb


def args():
    a = [x for x in sys.argv[1:] if x != "--"]
    if not a:
        sys.exit(__doc__)
    opt = {"--racine": "p_clk/p2c", "--long": "800"}
    pos, i = [], 0
    while i < len(a):
        if a[i] in opt:
            opt[a[i]] = a[i + 1]
            i += 2
        else:
            pos.append(a[i])
            i += 1
    return pos[0], opt["--racine"], float(opt["--long"])


def xy(it, um):
    """Centre de la broche (ses formes), sinon de l'instance."""
    bx = None
    try:
        bx = it.getBBox()
    except Exception:
        bx = None
    if bx is None or bx.xMax() - bx.xMin() == 0 and bx.yMax() - bx.yMin() == 0:
        bx = it.getInst().getBBox()     # dbBox : xMin, xMax, yMin, yMax
    return (bx.xMin() + bx.xMax()) / 2 / um, (bx.yMin() + bx.yMax()) / 2 / um


def est_tampon(inst):
    """Une entree et une sortie de signal, pas de bascule ni de macro."""
    m = inst.getMaster()
    if m.isBlock() or m.isPad():
        return None
    n = m.getName().lower()
    if any(k in n for k in ("df", "dl", "latch", "sdf")) and "dlygate" not in n:
        return None
    ent, sor = [], []
    for it in inst.getITerms():
        if it.getSigType() in ("POWER", "GROUND"):
            continue
        if it.isOutputSignal():
            sor.append(it)
        elif it.isInputSignal():
            ent.append(it)
    if len(ent) == 1 and len(sor) == 1:
        return sor[0]
    return None


def cle(it):
    """Identite d'une broche (sans getId) : instance / broche du modele."""
    return it.getInst().getName() + "/" + it.getMTerm().getName()


def pct(v, p):
    v = sorted(v)
    return v[min(len(v) - 1, int(p * (len(v) - 1) + 0.5))]


def main():
    try:
        sys.stdout.reconfigure(line_buffering=True)   # rien de perdu si OpenROAD s'arrete
    except Exception:
        pass
    chemin, racine, seuil = args()
    if not os.path.isfile(chemin):
        # read_db s'arrete sinon sur une exception C++ (basic_ios::clear) sans message clair
        sys.exit(f"{chemin} : fichier absent (find . -name '*.odb' | sort | tail -3)")
    db = odb.dbDatabase.create()
    odb.read_db(db, chemin)
    bloc = db.getChip().getBlock()
    um = bloc.getDbUnitsPerMicron()
    nom_i, nom_b = racine.split("/")
    inst = bloc.findInst(nom_i)
    if inst is None:
        sys.exit(f"instance {nom_i} absente")
    it0 = inst.findITerm(nom_b)
    if it0 is None or it0.getNet() is None:
        sys.exit(f"broche {racine} absente ou sans net")
    print(f"racine {racine} en ({xy(it0, um)[0]:.0f}, {xy(it0, um)[1]:.0f}) um, net {it0.getNet().getName()}")

    macros, regs, longs = [], [], []
    # pile : (iterm pilote, etages, longueur, chemin de noms)
    pile = [(it0, 0, 0.0, [])]
    vus = set()
    while pile:
        pil, n, lg, ch = pile.pop()
        net = pil.getNet()
        if net is None or net.getName() in vus:              # dbNet n'a pas getId en Python
            continue
        vus.add(net.getName())
        x0, y0 = xy(pil, um)
        charges = [it for it in net.getITerms() if it.isInputSignal() or not it.isOutputSignal()]
        charges = [it for it in charges if cle(it) != cle(pil)]
        pts = [xy(it, um) for it in charges] + [(x0, y0)]
        dp = (max(p[0] for p in pts) - min(p[0] for p in pts)) + (max(p[1] for p in pts) - min(p[1] for p in pts))
        if dp > seuil:
            longs.append((dp, pil.getInst().getName(), net.getName(), len(charges)))
        for it in charges:
            x, y = xy(it, um)
            d = abs(x - x0) + abs(y - y0)
            ci = it.getInst()
            if ci.getMaster().isBlock():
                macros.append((ci.getName(), n, lg + d, ch))
                continue
            sor = est_tampon(ci)
            if sor is not None:
                pile.append((sor, n + 1, lg + d, ch + [(ci.getName(), round(x), round(y), round(d))]))
            else:
                regs.append((ci.getName(), n, lg + d, x, y, ch))

    print("\nchemins vers les macros (etages, longueur estimee en um) :")
    for nom, n, lg, ch in sorted(macros):
        print(f"  {nom:40s} {n:3d} etages  {lg:7.0f} um")
    def debut(titre, ch):
        print(f"\n  debut du chemin vers {titre} :")
        for nom, x, y, d in ch[:16]:
            print(f"    {nom:32s} ({x:5d}, {y:5d})  +{d:5d} um")

    if macros:
        debut(macros[0][0], macros[0][3])

    if regs:
        ns = [r[1] for r in regs]
        ls = [r[2] for r in regs]
        xs = [r[3] for r in regs]
        ys = [r[4] for r in regs]
        print(f"\nregistres : {len(regs)}")
        print(f"  etages   min {min(ns)}  mediane {statistics.median(ns):.0f}  90 % {pct(ns, 0.9)}  max {max(ns)}")
        print(f"  longueur min {min(ls):.0f}  mediane {statistics.median(ls):.0f}  90 % {pct(ls, 0.9):.0f}  max {max(ls):.0f} um")
        print(f"  enveloppe 10-90 % : x {pct(xs, 0.1):.0f} - {pct(xs, 0.9):.0f}, y {pct(ys, 0.1):.0f} - {pct(ys, 0.9):.0f} um")
        print("  les plus loin :")
        loin = sorted(regs, key=lambda r: -r[2])
        for nom, n, lg, x, y, _ in loin[:5]:
            print(f"    {nom:24s} {n:3d} etages {lg:7.0f} um  ({x:.0f}, {y:.0f})")
        debut("le registre le plus loin, " + loin[0][0], loin[0][5])

    print(f"\nnets de l'arbre de plus de {seuil:.0f} um (demi-perimetre) :")
    for dp, pil, net, nc in sorted(longs, reverse=True)[:20]:
        print(f"  {dp:7.0f} um  pilote {pil:32s} {nc:3d} charges  net {net}")


try:
    main()
except Exception:                       # trace sur la sortie standard, avec le reste
    import traceback
    traceback.print_exc(file=sys.stdout)
    sys.exit(1)
