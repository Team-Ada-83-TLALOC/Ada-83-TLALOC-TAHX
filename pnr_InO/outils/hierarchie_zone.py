#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
# SPDX-License-Identifier: GPL-3.0-or-later
"""A quels blocs du RTL appartiennent les cellules d'une zone congestionnee (puce).

Usage (OpenROAD) :
  openroad -python -exit pnr_InO/outils/hierarchie_zone.py -- <run>/<etape>/tahx_puce.odb \
      [--zone x1,y1,x2,y2] [--seuil 0.25] [--niveaux 2] [--nets [--couche Metal3]]

Lit dans l'ODB :
  - toutes les categories de marqueurs (DRC Viewer) : nom, nombre, enveloppe, et les
    macros qu'elles recouvrent (pour savoir ce que sont des marqueurs) ;
  - les marqueurs de congestion du routage global (categorie dont le nom contient
    « route » ou « congest », comme congestion_nets.py), comptes par case de 100 um ;
  - les cellules standard placees.
Zone etudiee : --zone (um), sinon les cases de 100 um qui ont au moins --seuil fois le
nombre de marqueurs de la case la plus chargee.
Bloc d'une cellule : les cellules ont des noms generes (_12345_) ; on prend le prefixe
hierarchique le plus frequent parmi les nets nommes de ses broches de signal
(u_soc.u_xspi_a.etat[2] -> u_soc.u_xspi_a ; --niveaux composants apres u_soc, un de
plus sous u_soc.u_tahx_1). Cellules sans net nomme : « ? » ; remplissage, tap et
decap a part.
Ecrit, par bloc : surface sur toute la puce, barycentre, etendue (10e - 90e centiles
en x et en y), surface dans la zone et part de la zone ; puis l'utilisation de la zone
(cellules / surface libre des macros).
Marche sur l'ODB du placement global, du placement detaille ou du routage global.
--nets (ODB du routage global : guides) : nets dont un guide de --couche (toutes si
vide) tombe dans la zone, groupes par blocs relies a leurs extremites ; les tampons et
inverseurs sont traverses (un bus tamponne compte une fois, entre ses vrais bouts) ;
macros notees M:<instance>, plots P:<plot>.
"""
import collections
import re
import sys

import odb


def args():
    a = [x for x in sys.argv[1:] if x != "--"]
    if not a:
        sys.exit(__doc__)
    opt = {"--zone": "", "--seuil": "0.25", "--niveaux": "2", "--couche": "Metal3"}
    pos, i = [], 0
    global NETS
    NETS = "--nets" in a
    a = [x for x in a if x != "--nets"]
    while i < len(a):
        if a[i] in opt:
            opt[a[i]] = a[i + 1]
            i += 2
        else:
            pos.append(a[i])
            i += 1
    zone = tuple(float(v) for v in opt["--zone"].split(",")) if opt["--zone"] else None
    return pos[0], zone, float(opt["--seuil"]), int(opt["--niveaux"]), opt["--couche"]


def categories(cat_list):
    for c in cat_list:
        yield c
        try:
            yield from categories(c.getMarkerCategories())
        except AttributeError:
            pass


GENERE = re.compile(r"^(_\d+_|net\d+|ANTENNA.*|clknet.*|split\d+|rebuffer\d+|hold\d+)$")


def prefixe(nom, niveaux):
    parts = nom.replace("\\", "").split(".")
    if len(parts) > 1 and parts[1] == "u_noyau":                # TAHX_SOC entoure du BSR (4 decembre)
        parts = parts[:1] + parts[2:]
    if len(parts) < 2:
        return None
    if parts[0] != "u_soc":
        return parts[0] if len(parts) > 1 else None
    n = 1 + niveaux + (1 if len(parts) > 2 and parts[1] == "u_tahx_1" else 0)
    return ".".join(parts[:min(n, len(parts) - 1)])


def centile(v, p):
    v = sorted(v)
    return v[min(len(v) - 1, int(p * len(v)))]


def main():
    chemin, zone, seuil, niveaux, couche = args()
    db = odb.dbDatabase.create()
    odb.read_db(db, chemin)
    block = db.getChip().getBlock()
    u = block.getDbUnitsPerMicron()
    print(chemin)

    macros = []
    for inst in block.getInsts():
        if inst.getMaster().isBlock():
            b = inst.getBBox()
            macros.append((inst.getName(), b.xMin() / u, b.yMin() / u, b.xMax() / u, b.yMax() / u))

    # --- toutes les categories de marqueurs
    print("\ncategories de marqueurs :")
    boites = []
    for c in categories(block.getMarkerCategories()):
        try:
            ms = list(c.getMarkers())
        except AttributeError:
            continue
        if not ms:
            continue
        bx = [(m.getBBox().xMin() / u, m.getBBox().yMin() / u, m.getBBox().xMax() / u,
               m.getBBox().yMax() / u) for m in ms]
        sur = collections.Counter()
        for x1, y1, x2, y2 in bx:
            cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
            for nom, a, b, c2, d in macros:
                if a <= cx <= c2 and b <= cy <= d:
                    sur[nom.split(".")[-1]] += 1
                    break
            else:
                sur["(hors macros)"] += 1
        print(f"  {c.getName()[:60]:60s} {len(ms):6d}  x {min(b[0] for b in bx):.0f}..{max(b[2] for b in bx):.0f}"
              f"  y {min(b[1] for b in bx):.0f}..{max(b[3] for b in bx):.0f}  ; "
              + ", ".join(f"{k} {v}" for k, v in sur.most_common(5)))
        nom = c.getName().lower()
        if "route" in nom or "congest" in nom:
            boites += bx

    # --- zone
    if zone is None:
        if not boites:
            sys.exit("aucun marqueur de congestion : donner --zone x1,y1,x2,y2")
        cases = collections.Counter((int((b[0] + b[2]) / 200), int((b[1] + b[3]) / 200)) for b in boites)
        maxi = max(cases.values())
        retenues = {k for k, v in cases.items() if v >= seuil * maxi}
        print(f"\nmarqueurs de congestion : {len(boites)} ; case la plus chargee {maxi} ; "
              f"{len(retenues)} cases de 100 um retenues (>= {seuil:g} x max) :")
        for (i, j), v in sorted(cases.items(), key=lambda t: -t[1])[:15]:
            print(f"   x {i * 100:5d}..{i * 100 + 100:5d}  y {j * 100:5d}..{j * 100 + 100:5d} : {v}")

        def dans(x, y):
            return (int(x // 100), int(y // 100)) in retenues
        surf_zone = len(retenues) * 1e4
        libre = 0.0
        for (i, j) in retenues:
            occ = 0.0
            for _, a, b, c2, d in macros:
                ox = max(0, min(c2, i * 100 + 100) - max(a, i * 100))
                oy = max(0, min(d, j * 100 + 100) - max(b, j * 100))
                occ += ox * oy
            libre += 1e4 - min(1e4, occ)
    else:
        x1, y1, x2, y2 = zone

        def dans(x, y):
            return x1 <= x <= x2 and y1 <= y <= y2
        surf_zone = (x2 - x1) * (y2 - y1)
        libre = surf_zone
        for _, a, b, c2, d in macros:
            libre -= max(0, min(c2, x2) - max(a, x1)) * max(0, min(d, y2) - max(b, y1))
        print(f"\nzone x {x1:g}..{x2:g}, y {y1:g}..{y2:g} um")

    # --- cellules standard
    bloc_de = {}
    tot = collections.defaultdict(float)
    dz = collections.defaultdict(float)
    pts = collections.defaultdict(list)
    nz = collections.Counter()
    for inst in block.getInsts():
        m = inst.getMaster()
        if m.isBlock() or m.getType() in ("PAD", "PAD_INOUT", "PAD_INPUT", "PAD_OUTPUT", "PAD_POWER",
                                           "PAD_SPACER", "ENDCAP", "COVER") or m.getType().startswith("PAD"):
            continue
        b = inst.getBBox()
        x, y = (b.xMin() + b.xMax()) / 2 / u, (b.yMin() + b.yMax()) / 2 / u
        aire = (b.xMax() - b.xMin()) * (b.yMax() - b.yMin()) / u / u
        mn = m.getName().lower()
        if "fill" in mn or "decap" in mn or "tap" in mn:
            bloc = "(remplissage, tap, decap)"
        else:
            vus = collections.Counter()
            for it in inst.getITerms():
                n = it.getNet()
                if n is None or n.getSigType() in ("POWER", "GROUND"):
                    continue
                nom = n.getName()
                if GENERE.match(nom.replace("\\", "")):
                    continue
                p = prefixe(nom, niveaux)
                if p:
                    vus[p] += 1
            bloc = vus.most_common(1)[0][0] if vus else "?"
        bloc_de[inst.getName()] = bloc
        tot[bloc] += aire
        pts[bloc].append((x, y, aire))
        if dans(x, y):
            dz[bloc] += aire
            nz[bloc] += 1

    s_tot = sum(dz.values())
    print(f"\nzone : surface {surf_zone / 1e6:.3f} mm2, hors macros {libre / 1e6:.3f} mm2 ; cellules "
          f"{s_tot / 1e6:.4f} mm2 ({100 * s_tot / max(libre, 1):.0f} % de la surface libre)")
    print(f"\n{'bloc':42s} {'puce um2':>10s} {'barycentre':>15s} {'x 10-90 %':>13s} {'y 10-90 %':>13s}"
          f" {'zone um2':>9s} {'cell.':>6s} {'% zone':>6s}")
    for bloc in sorted(tot, key=lambda k: -dz.get(k, 0)):
        p = pts[bloc]
        a = sum(t[2] for t in p)
        bx = sum(t[0] * t[2] for t in p) / a
        by = sum(t[1] * t[2] for t in p) / a
        xs = [t[0] for t in p]
        ys = [t[1] for t in p]
        print(f"{bloc[:42]:42s} {tot[bloc]:10.0f} {bx:7.0f},{by:6.0f} {centile(xs, .1):6.0f}-{centile(xs, .9):<6.0f}"
              f" {centile(ys, .1):6.0f}-{centile(ys, .9):<6.0f} {dz.get(bloc, 0):9.0f} {nz.get(bloc, 0):6d}"
              f" {100 * dz.get(bloc, 0) / max(s_tot, 1):6.1f}")


    if NETS:
        nets_zone(block, u, dans, bloc_de, couche)


TAMPON = re.compile(r"buf|inv|dly|clkbuf", re.I)


def nets_zone(block, u, dans, bloc_de, couche):
    """Nets traversant la zone, groupes par blocs de leurs vrais bouts (tampons traverses)."""
    def bout(it):
        inst = it.getInst()
        m = inst.getMaster()
        if m.isBlock():
            return "M:" + inst.getName().split(".")[-1]
        if m.getType().startswith("PAD"):
            return "P:" + inst.getName()
        return bloc_de.get(inst.getName(), "?")

    def est_tampon(inst):
        m = inst.getMaster()
        return not m.isBlock() and not m.getType().startswith("PAD") and TAMPON.search(m.getName())

    vus_net = set()
    paires = collections.Counter()
    par_bloc = collections.Counter()
    for net in block.getNets():
        if net.getSigType() in ("POWER", "GROUND") or net.getName() in vus_net:
            continue
        try:
            gs = list(net.getGuides())
        except AttributeError:
            sys.exit("dbNet.getGuides() absent : OpenROAD trop ancien, ou guides non gardes")
        if not any((not couche or g.getLayer().getName() == couche) and
                   dans((g.getBox().xMin() + g.getBox().xMax()) / 2 / u,
                        (g.getBox().yMin() + g.getBox().yMax()) / 2 / u) for g in gs):
            continue
        # remonter la chaine de tampons dans les deux sens : un groupe de nets = un bus
        groupe, a_voir, bouts = set(), [net], set()
        while a_voir and len(groupe) < 400:
            n = a_voir.pop()
            if n.getName() in groupe:
                continue
            groupe.add(n.getName())
            for it in n.getITerms():
                inst = it.getInst()
                if est_tampon(inst):
                    for it2 in inst.getITerms():
                        n2 = it2.getNet()
                        if n2 is not None and n2.getSigType() not in ("POWER", "GROUND") \
                                and n2.getName() not in groupe:
                            a_voir.append(n2)
                else:
                    bouts.add(bout(it))
        vus_net |= groupe
        cle = " <-> ".join(sorted(bouts)[:4]) + (" ..." if len(bouts) > 4 else "")
        paires[cle] += 1
        for b in bouts:
            par_bloc[b] += 1
    print(f"\nnets (tampons traverses) avec un guide {couche or 'toutes couches'} dans la zone : "
          f"{sum(paires.values())}")
    print("par bloc touche :")
    for b, k in par_bloc.most_common(25):
        print(f"   {b[:50]:50s} {k:5d}")
    print("par groupe de bouts :")
    for c, k in paires.most_common(40):
        print(f"   {k:5d}  {c}")


if __name__ == "__main__":
    main()
