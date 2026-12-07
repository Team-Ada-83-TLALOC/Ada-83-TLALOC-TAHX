#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
# SPDX-License-Identifier: GPL-3.0-or-later
"""Configuration LibreLane de la puce TAHX : TAHX_SOC (8 macros + logique du SoC) dans
sa couronne de plots, flux Chip de LibreLane 3.

Usage : pnr_InO/puce/generer_puce.py [plan] [--periode 31.25] [--anneau 380]
                                     [--marge 150] [--marge-haut M] [--lef vues]
                                     [--gds auto|vues|fantome] [--sans ETAPE ...]
                                     [--sans-antennes] [--verif] [--densite 60]
                                     [--padding 0] [--molle x1,y1,x2,y2 ...]
                                     [--decale MACRO=dx,dy ...] [--drt-antennes 2]
                                     [--diodes] [--marge-hold 0.2]
                                     [--sans-reparations-grt] [--sdc-xspi] [--var CLE=VALEUR ...]
                                     [--sans-horloge] [--tours-horloge 3]
                                     [--remplissage dense|pdk] [--ecart-remplissage 0.42]
                                     [--origine-remplissage auto|fixe|multi] [--barres-remplissage 12,8,4]
Ecrit pnr_InO/puce/config_puce_<plan>.yaml (plan v11h par defaut). Avant :
  pnr_InO/puce/extraire_soc.sh     # src/tahx_soc_sommet.v (TAHX_SOC hors macros)
  pnr_InO/puce/plots.py            # src/tahx_puce.v (plots), listes PAD_*
Puis : cd pnr_InO/puce && librelane config_puce_v11h.yaml

Geometrie :
  - coeur (CORE_AREA) : la puce de l'assemblage, telle que generer_config.py la calcule
    (boite des macros du plan, marges --marge, --marge-haut), decalee de --anneau um
    (arrondi a 0,48 en x et 0,42 en y : les macros restent sur les pistes) ;
  - DIE_AREA : coeur + anneau de chaque cote, arrondi au micron et ajuste pour que
    pad_cfg.tcl de LibreLane tombe juste (reste de chaque cote multiple du site de
    plot de 1 um) ;
  - anneau : PAD_EDGE_SPACING (140 um, PDK, anneau de garde), plots 180 um, puis
    l'anneau d'alimentation du coeur (PDN_CORE_RING, 2 x (15 + 5) um) et ~20 um ;
  - plots : COTES de plots.py, repartis a pas constant par LibreLane, plots de soudure
    bondpad_70x70_5L du gabarit d'IHP (ip/bondpad_70x70, Apache-2.0).
Alimentation : nets VDD / VSS (coeur), IOVDD / IOVSS (plots) ; grille du PDK, anneau du
  coeur relie aux plots VDD / VSS (PDN_CORE_RING_CONNECT_TO_PADS), peignes de
  assemblage/pdn_peigne.tcl pour les macros (VPWR / VGND des macros sur VDD / VSS,
  PDN_MACRO_CONNECTIONS), OBS peigne des LEF (generer_config.py).
Macros : memes vues, GDS et .lib que l'assemblage (generer_config.py), instances
  u_soc.u_noyau.u_tahx_1.<...> (u_noyau depuis le BSR, 4 decembre).
Antennes (21 novembre, RUN_2026-11-19_11-35-08) : le premier routage detaille finit a 0
  violation en 5 iterations (40 min) ; puis la boucle d'antennes de LibreLane
  (DRT_ANTENNA_REPAIR_ITERS, 3 par defaut) insere 1 317 diodes apres coup
  (repair_antennas -allow_congestion) et RELANCE tout le routage : 35 h et 4 violations
  restantes, au pied des broches d'emission d'entier, puis un deuxieme tour (144
  diodes). Corriger les antennes AVANT le routage detaille (--avec-antennes, ou
  --diodes) et limiter --drt-antennes ; --drt-antennes 0 donne en 40 min une puce
  routee sans DRC pour lire la STA, antennes non corrigees.
Remplissage (KLayout.Filler) : par defaut remplissage/remplir.py, plus dense que celui
  du PDK en Metal2 a Metal4 (barres de 1 x 12, 8 et 4 um dans le sens prefere puis carres de 1 um,
  a 0,42 um, origine par ilot : couloirs libres de 1,84 um au lieu de 3,34 um) ; le PDK laissait 61 / 41 / 37 fenetres de 800 um sous
  25 % (MxFil.h) et Metal2 a 32,7 % (M2.j), dans les zones routees (passation § 5.13).
  --remplissage pdk revient au script du PDK.
Etapes sautees : celles de l'assemblage (sans LVS, sans DRC Magic / KLayout pour un
  premier essai ; --verif garde le LVS), Checker.IllegalOverlap (gabarit d'IHP).
  Le DRC KLayout reste saute meme avec --verif (il ne finit pas sur la puce : calcul de
  connectivite sur un coeur) : DRC par drc_puce.sh (minimal, antennes) sur le GDS final ;
  --drc-dans-flux pour le garder. Le LVS Magic exige Magic >= 8.3.657 (passation § 5.13).
Antennes (29 novembre) : OpenROAD.RepairAntennas gardee par defaut (--sans-antennes),
  --drt-antennes 2, --marge-hold 0.2 : 971 diodes, 0 violation au controle d'IHP.
Horloge (6 decembre, passation § 5.18) : etape TAHX.ReparerHorloge (greffon
  librelane_plugin_tahx de ce dossier) inseree apres OpenROAD.CTS : repair_clock_nets
  sur les positions legalisees, puis legalisation, --tours-horloge fois. Le cts.tcl de
  LibreLane coupe les fils d'horloge AVANT la legalisation, qui repousse ensuite les
  tampons poses en travers des macros (jusqu'a 940 um) : fils de 1 000 a 1 800 um, ecart
  de 1 ns entre feuilles voisines, hold. LibreLane doit etre lance depuis ce dossier
  (le greffon est cherche dans sys.path) ; --sans-horloge pour s'en passer.
Periode (6 decembre) : 31,25 ns (32 MHz), setup +0,46 ns au coin lent avec BSR et xSPI
  etendu (RUN_2026-12-05_12-31-03).
"""
import argparse
import json
import math
import os
import sys

ICI = os.path.dirname(os.path.abspath(__file__))
ASSEMBLAGE = os.path.join(ICI, "..", "assemblage")
sys.path.insert(0, ASSEMBLAGE)
sys.path.insert(0, ICI)
import generer_config as G          # noqa: E402  (assemblage : vues, OBS, GDS)
import plots as P                   # noqa: E402

C = G.C
PREFIXE_INST = "u_soc.u_noyau.u_tahx_1."   # TAHX_SOC = noyau + BSR (4 decembre)
BORD = 140.0          # PAD_EDGE_SPACING du PDK
COIN = 180.0          # sg13cmos5l_Corner
PLOT_L, SITE = 80.0, 1.0
BONDPAD = "bondpad_70x70_5L"


def cote_ok(longueur, n):
    """Reproduit pad_cfg.tcl : True si le reste de chaque bout est un multiple du site."""
    side = longueur - 2 * BORD - 2 * COIN
    fill = side - n * PLOT_L
    if fill < 0:
        return False
    sp = round(math.floor(fill / (n + 1) / SITE) * SITE * 1000) / 1000
    space_side = round((fill - sp * (n - 1)) / 2 * 1000) / 1000
    return space_side == round(math.floor(space_side / SITE) * SITE * 1000) / 1000


def dimension(minimum, cotes):
    """Plus petite longueur entiere >= minimum qui convient a chaque cote (nombres de plots)."""
    v = math.ceil(minimum)
    while not all(cote_ok(v, n) for n in cotes):
        v += 1
    return v


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("plan", nargs="?", default="v11h")
    ap.add_argument("--periode", type=float, default=31.25,
                    help="ns ; 31,25 (32 MHz) depuis le BSR et le xSPI etendu (6 decembre, "
                         "passation § 5.18) ; 28,7 : puce du 29 novembre (§ 5.14)")
    ap.add_argument("--anneau", type=float, default=380.0,
                    help="um du bord de la puce au coeur, de chaque cote")
    ap.add_argument("--marge", type=float, default=150.0)
    ap.add_argument("--marge-haut", type=float, default=None)
    ap.add_argument("--lef", default="vues")
    ap.add_argument("--gds", default="auto", choices=["auto", "fantome", "vues"])
    ap.add_argument("--sans", action="append", default=[], metavar="ETAPE")
    ap.add_argument("--avec-antennes", action="store_true",
                    help="(par defaut depuis le 29 novembre, garde pour compatibilite)")
    ap.add_argument("--sans-antennes", action="store_true",
                    help="sauter OpenROAD.RepairAntennas (diodes apres le routage global) ; "
                         "par defaut gardee (918 antennes sans elle, 0 au controle d'IHP avec)")
    ap.add_argument("--densite", type=int, default=60,
                    help="PL_TARGET_DENSITY_PCT (densite locale maximale du placement global)")
    ap.add_argument("--padding", type=int, default=0,
                    help="GPL_CELL_PADDING et DPL_CELL_PADDING (sites de 0,48 um de chaque cote)")
    ap.add_argument("--molle", action="append", default=[], metavar="x1,y1,x2,y2",
                    help="zone ou le placement global ne met pas de cellules (PL_SOFT_OBSTRUCTIONS, "
                         "um) ; les tampons des reparations peuvent y aller")
    ap.add_argument("--decale", action="append", default=[], metavar="MACRO=dx,dy",
                    help="deplace une macro du plan (um, arrondi a 0,48 / 0,42), ex. "
                         "ino_exec_arith=0,-120 ; verifie halos et coeur")
    ap.add_argument("--drt-antennes", type=int, default=2, metavar="N",
                    help="DRT_ANTENNA_REPAIR_ITERS : tours de reparation d'antennes apres le routage "
                         "detaille (chacun insere des diodes puis RELANCE tout le routage detaille) ; "
                         "0 : aucun")
    ap.add_argument("--diodes", action="store_true",
                    help="RUN_HEURISTIC_DIODE_INSERTION : diodes placees avant le routage "
                         "(Odb.HeuristicDiodeInsertion)")
    ap.add_argument("--marge-hold", type=float, default=0.2, metavar="NS",
                    help="GRT_RESIZER_HOLD_SLACK_MARGIN (defaut de LibreLane : 0,05 ns), marge de "
                         "la reparation du hold apres le routage global")
    ap.add_argument("--sans-reparations-grt", action="store_true",
                    help="ne pas activer RUN_POST_GRT_DESIGN_REPAIR et RUN_POST_GRT_RESIZER_TIMING "
                         "(faux par defaut dans LibreLane, vrais dans les configurations des "
                         "macros) : sans eux, ni slew ni hold ne sont repares apres la CTS "
                         "avec les fils du routage global")
    ap.add_argument("--sdc-xspi", action="store_true",
                    help="STA de signature avec tahx_puce_xspi.sdc (budget d'E/S xSPI, "
                         "budget_xspi/budget_xspi.py sdc) ; placement et routage gardent tahx_puce.sdc")
    ap.add_argument("--sans-horloge", action="store_true",
                    help="ne pas inserer TAHX.ReparerHorloge apres OpenROAD.CTS (greffon "
                         "librelane_plugin_tahx : fils d'horloge recoupes apres la legalisation)")
    ap.add_argument("--tours-horloge", type=int, default=3, metavar="N",
                    help="TAHX_HORLOGE_TOURS : tours repair_clock_nets puis legalisation")
    ap.add_argument("--var", action="append", default=[], metavar="CLE=VALEUR",
                    help="variable LibreLane ajoutee telle quelle a la fin de la configuration "
                         "(essais : CTS_DELAY_BUFFER_DERATE_PCT=..., CTS_CLK_MAX_WIRE_LENGTH=...) ; "
                         "remplace une variable deja ecrite")
    ap.add_argument("--remplissage", default="dense", choices=["dense", "pdk"],
                    help="KLayout.Filler : dense (remplissage/remplir.py) ou script du PDK")
    ap.add_argument("--ecart-remplissage", type=float, default=0.42, metavar="UM",
                    help="remplissage dense : ecart au metal dessine (>= 0,42, MxFil.c ; plus "
                         "grand = moins de capacite ajoutee aux fils)")
    ap.add_argument("--origine-remplissage", default="multi", choices=["auto", "fixe", "multi"],
                    help="remplissage dense, petits carres : origine par ilot (auto), grille "
                         "fixe, ou origines multiples (multi, plus long)")
    ap.add_argument("--barres-remplissage", default="12,8,4", metavar="L1,L2,...",
                    help="remplissage dense : longueurs (um) des barres de 1 um dans le sens "
                         "prefere de la couche, posees de la plus longue a la plus courte "
                         "avant les carres (0 = sans)")
    ap.add_argument("--activ-partout", action="store_true",
                    help="remplissage dense : Activ / GatPoly aussi dans le coeur (mode deep, "
                         "tres lent sur cette puce) ; par defaut, seulement entre le coeur et "
                         "l'anneau de garde")
    ap.add_argument("--verif", action="store_true",
                    help="garder le LVS (saute par defaut au premier essai)")
    ap.add_argument("--drc-dans-flux", action="store_true",
                    help="avec --verif, garder aussi KLayout.DRC dans le flux (ne finit pas sur "
                         "la puce ; drc_puce.sh a la place)")
    a = ap.parse_args()

    for f in ("tahx_puce.v", "tahx_soc_sommet.v"):
        if not os.path.isfile(os.path.join(ICI, "src", f)):
            sys.exit(f"src/{f} absent : lancer extraire_soc.sh et plots.py")

    # coeur : la puce de l'assemblage (meme calcul que generer_config.py)
    plan = C.PLANS[a.plan]
    vlef = C.version_lef(a.plan, a.lef)
    tailles = {m: C.lire_lef(C.lef_macro(m, vlef))[:2] for m in plan["R"]}
    X0 = min(x for x, y in plan["R"].values())
    Y0 = min(y for x, y in plan["R"].values())
    W = max(x + tailles[m][0] for m, (x, y) in plan["R"].items()) - X0
    H = max(y + tailles[m][1] for m, (x, y) in plan["R"].items()) - Y0
    MX, MY = G.grille(a.marge, G.PAS), G.grille(a.marge, G.PAS_Y)
    MH = a.marge_haut if a.marge_haut is not None else plan.get("MARGE_HAUT", a.marge)
    MH = G.grille(MH, G.PAS_Y)
    CW, CH = G.grille(W + 2 * MX, G.PAS), G.grille(H + MY + MH, G.PAS_Y)
    OX, OY = G.grille(a.anneau, G.PAS), G.grille(a.anneau, G.PAS_Y)
    n = {c: len(v) for c, v in P.COTES.items()}
    DW = dimension(OX + CW + a.anneau, (n["SOUTH"], n["NORTH"]))
    DH = dimension(OY + CH + a.anneau, (n["EAST"], n["WEST"]))
    for c, nb in n.items():
        if nb * PLOT_L > (DW if c in ("SOUTH", "NORTH") else DH) - 2 * (BORD + COIN):
            sys.exit(f"trop de plots au cote {c}")

    decale = {}
    for d in a.decale:
        m, _, v = d.partition("=")
        if m not in plan["R"]:
            sys.exit(f"--decale {d} : macro inconnue ({', '.join(plan['R'])})")
        dx, dy = (float(t) for t in v.split(","))
        decale[m] = (G.grille(dx, G.PAS), G.grille(dy, G.PAS_Y))

    def position(m):
        x, y = plan["R"][m]
        dx, dy = decale.get(m, (0.0, 0.0))
        return (round(OX + MX + x - X0 + dx, 2),
                round(OY + MY + (H - (y - Y0 + tailles[m][1])) + dy, 2))

    # macros deplacees : dans le coeur, sans chevauchement des halos (10 um)
    boites = {m: (position(m)[0], position(m)[1], position(m)[0] + tailles[m][0],
                  position(m)[1] + tailles[m][1]) for m in plan["R"]}
    for m in decale:
        x1, y1, x2, y2 = boites[m]
        if x1 < OX + 10 or y1 < OY + 10 or x2 > OX + CW - 10 or y2 > OY + CH - 10:
            sys.exit(f"--decale : {m} sort du coeur ({x1}, {y1}, {x2}, {y2})")
        for autre, (a1, b1, a2, b2) in boites.items():
            if autre != m and x1 < a2 + 20 and a1 < x2 + 20 and y1 < b2 + 20 and b1 < y2 + 20:
                sys.exit(f"--decale : {m} trop pres de {autre} (halos de 10 um)")

    hors = [m for m in plan["R"]
            if not (G.sur_grille(position(m)[0], G.PAS) and G.sur_grille(position(m)[1], G.PAS_Y))]
    sans = list(a.sans)
    if a.sans_antennes and "OpenROAD.RepairAntennas" not in sans:
        sans.append("OpenROAD.RepairAntennas")

    L = []
    w = L.append
    w("# Puce TAHX (TAHX_SOC dans sa couronne de plots) : genere par pnr_InO/puce/generer_puce.py,")
    w(f"# plan '{a.plan}'. Ne pas modifier a la main.")
    w("meta:\n  version: 2\n  flow: Chip\n  substituting_steps:")
    etapes = ["Magic.SpiceExtraction", "Checker.IllegalOverlap", "Netgen.LVS", "Checker.LVS",
              "KLayout.Antenna", "Checker.KLayoutAntenna"]
    if a.verif:
        etapes = ["Checker.IllegalOverlap", "KLayout.Antenna", "Checker.KLayoutAntenna"]
    for s in etapes + [x for x in sans if x not in etapes]:
        w(f"    {s}: null")
    if not a.sans_horloge:
        if not os.path.exists(os.path.join(ICI, "librelane_plugin_tahx", "__init__.py")):
            sys.exit("librelane_plugin_tahx absent de pnr_InO/puce (ou --sans-horloge)")
        # greffon de ce dossier : fils d'horloge recoupes apres la legalisation de la CTS
        w('    "+OpenROAD.CTS": TAHX.ReparerHorloge')
    w("PDK: ihp-sg13cmos5l")
    w("DESIGN_NAME: tahx_puce")
    w("VERILOG_FILES:\n  - dir::src/tahx_puce.v\n  - dir::src/tahx_soc_sommet.v")
    w("PRIMARY_GDSII_STREAMOUT_TOOL: klayout")
    # GDS des macros ecrits par KLayout, sans contour PR (189/4) : Magic.StreamOut s'arrete
    # (« Failed to extract PR boundary from GDSII view of macro »). DRC de signature par
    # KLayout (jeu de regles d'IHP) ; ni flux Magic, ni DRC Magic, ni XOR Magic / KLayout.
    w("RUN_MAGIC_STREAMOUT: false\nRUN_MAGIC_DRC: false\nRUN_KLAYOUT_XOR: false")
    w(f"CLOCK_PORT: CLK\nCLOCK_NET: p_clk/p2c\nCLOCK_PERIOD: {a.periode:g}")
    signoff = "tahx_puce.sdc"
    if a.sdc_xspi:
        # STA de signature avec le budget d'E/S xSPI (budget_xspi/budget_xspi.py sdc)
        if not os.path.exists(os.path.join(ICI, "tahx_puce_xspi.sdc")):
            sys.exit("--sdc-xspi : tahx_puce_xspi.sdc absent (python3 budget_xspi/budget_xspi.py sdc)")
        signoff = "tahx_puce_xspi.sdc"
    w(f"PNR_SDC_FILE: dir::tahx_puce.sdc\nSIGNOFF_SDC_FILE: dir::{signoff}\n"
      "FALLBACK_SDC: dir::tahx_puce.sdc")
    w("SYNTH_STRATEGY: \"DELAY 1\"\nSYNTH_CORNER: nom_slow_1p08V_125C")
    w("PNR_CORNERS: [nom_slow_1p08V_125C, nom_fast_1p32V_m40C]")
    w(f"PL_TIMING_DRIVEN: true\nPL_ROUTABILITY_DRIVEN: true\nPL_TARGET_DENSITY_PCT: {a.densite}")
    if a.padding:
        w(f"GPL_CELL_PADDING: {a.padding}\nDPL_CELL_PADDING: {a.padding}")
    if a.molle:
        w("PL_SOFT_OBSTRUCTIONS:")
        for z in a.molle:
            v = [float(t) for t in z.split(",")]
            if len(v) != 4 or v[0] >= v[2] or v[1] >= v[3]:
                sys.exit(f"--molle {z} : x1,y1,x2,y2 attendus")
            w(f"  - [{v[0]:g}, {v[1]:g}, {v[2]:g}, {v[3]:g}]")
    w("GRT_ALLOW_CONGESTION: true")
    w("LAYERS_RC:\n  \"*\":\n"
      "    Metal1: { res: 8.54576E-03, cap: 1.0E-10 }\n"
      "    Metal2: { res: 2.53519E-03, cap: 1.69121E-04 }\n"
      "    Metal3: { res: 1.54329E-03, cap: 1.82832E-04 }\n"
      "    Metal4: { res: 6.31424E-04, cap: 1.66454E-04 }")
    w("DESIGN_REPAIR_MAX_WIRE_LENGTH: 500\nGRT_DESIGN_REPAIR_MAX_WIRE_LENGTH: 500")
    w("DESIGN_REPAIR_MAX_SLEW_PCT: 25\nGRT_DESIGN_REPAIR_MAX_SLEW_PCT: 25")
    # 300 um (assemblage) : repair_clock_nets coupait apres l'equilibrage de la CTS
    # l'arbre des registres, qui couvre la puce (318 tampons, registres ~3 ns en
    # retard, cellules de hold en masse ; RSZ-0065 : optimum ~2 278 um). 2000 : 13
    # tampons (STA du 22 novembre, passation § 5.8 - 5.9), mais des nets de feuille
    # longs (0,72 pF) et du hold entre registres. 1000 : 50 tampons, 12 delaybuf vers
    # les macros, hold propre (passation § 5.11).
    w("CTS_CLK_MAX_WIRE_LENGTH: 1000\nCTS_DISTANCE_BETWEEN_BUFFERS: 300")
    if not a.sans_horloge:
        # repair_clock_nets de cts.tcl tourne avant la legalisation : TAHX.ReparerHorloge
        # le relance apres, sur les vraies positions (passation § 5.18)
        w(f"TAHX_HORLOGE_FIL_MAX: 1000\nTAHX_HORLOGE_TOURS: {a.tours_horloge}")
    w("DIODE_CELL: sg13cmos5l_antennanp/A")
    w(f"DRT_ANTENNA_REPAIR_ITERS: {a.drt_antennes}")
    if not a.sans_reparations_grt:
        # comme les macros : reparations (slew, cap, puis setup et hold) apres le routage
        # global ; sans elles, GRT_DESIGN_REPAIR_* et GRT_RESIZER_* sont sans effet
        w("RUN_POST_GRT_DESIGN_REPAIR: true\nRUN_POST_GRT_RESIZER_TIMING: true")
    if a.marge_hold is not None:
        w(f"GRT_RESIZER_HOLD_SLACK_MARGIN: {a.marge_hold:g}")
    if a.remplissage == "dense":
        try:
            barres = sorted((float(x) for x in a.barres_remplissage.split(",")), reverse=True)
        except ValueError:
            sys.exit(f"--barres-remplissage : liste de longueurs en um ({a.barres_remplissage})")
        a.barres_remplissage = ",".join(f"{x:g}" for x in barres)
        if a.ecart_remplissage < 0.42:
            sys.exit("--ecart-remplissage : 0,42 um au moins (MxFil.c)")
        # reglages dans remplissage/reglages.json, lu par remplir.py : toutes les versions
        # de LibreLane n'ont pas KLAYOUT_FILLER_DEFINES (« Unknown key »)
        with open(os.path.join(ICI, "remplissage", "reglages.json"), "w") as f:
            reg = {"ecart_metal": a.ecart_remplissage, "origine": a.origine_remplissage,
                   "barres": a.barres_remplissage}
            if not a.activ_partout:
                # Activ / GatPoly seulement hors du coeur (remplissage_activ.lym)
                reg["coeur"] = [OX, OY, round(OX + CW, 2), round(OY + CH, 2)]
            json.dump(reg, f)
            f.write("\n")
        w("# remplissage metal dense (remplissage/remplir.py et reglages.json, passation § 5.13)")
        w("KLAYOUT_FILLER_SCRIPT: dir::remplissage/remplir.py")
    for kv in a.var:
        if "=" not in kv:
            sys.exit(f"--var {kv} : CLE=VALEUR attendu")
        cle, val = kv.split("=", 1)
        L[:] = [x for l in L for x in l.split("\n") if not x.startswith(cle + ":")]   # la derniere gagne
        w(f"{cle}: {val}")
    if a.diodes:
        w("RUN_HEURISTIC_DIODE_INSERTION: true")
    w(f"# coeur = puce de l'assemblage ({CW} x {CH}, marges {MX} / {MY} / haut {MH}), "
      f"decale de ({OX}, {OY})")
    w(f"FP_SIZING: absolute\nDIE_AREA: [0, 0, {DW}, {DH}]")
    w(f"CORE_AREA: [{OX}, {OY}, {round(OX + CW, 2)}, {round(OY + CH, 2)}]")
    w("FP_MACRO_HORIZONTAL_HALO: 10\nFP_MACRO_VERTICAL_HALO: 10")
    w("# plots (pnr_InO/puce/plots.py) : ordre de place_pad, gauche -> droite (S, N), "
      "bas -> haut (E, O)")
    for cle, insts in P.pad_lists().items():
        w(f"{cle}:")
        for i in insts:
            w(f"  - {i}")
    w(f"PAD_BONDPAD_NAME: {BONDPAD}")
    w(f"EXTRA_LEFS:\n  - dir::ip/bondpad_70x70/lef/{BONDPAD}.lef")
    w(f"EXTRA_GDS:\n  - dir::ip/bondpad_70x70/gds/{BONDPAD}.gds")
    w(f"IGNORE_DISCONNECTED_MODULES:\n  - {BONDPAD}")
    w("# plusieurs plots par domaine d'alimentation")
    w("MAGIC_EXT_UNIQUE: notopports")
    w("VDD_NETS: [VDD]\nGND_NETS: [VSS]")
    w("# grille du PDK + anneau du coeur relie aux plots + peignes des macros (assemblage)")
    w("PDN_CFG: dir::../assemblage/pdn_peigne.tcl\nPDN_HORIZONTAL_HALO: 10\nPDN_VERTICAL_HALO: 10")
    w("PDN_CORE_RING: true\nPDN_CORE_RING_CONNECT_TO_PADS: true\nPDN_ENABLE_PINS: false")
    w("# 30 um au plus sans fentes (gabarit d'IHP)")
    w("PDN_CORE_RING_VWIDTH: 15\nPDN_CORE_RING_HWIDTH: 15\n"
      "PDN_CORE_RING_VSPACING: 5\nPDN_CORE_RING_HSPACING: 5")
    w("PDN_MACRO_CONNECTIONS:")
    for m in plan["R"]:
        w(f"  - \"{PREFIXE_INST}{G.INST[m]} VDD VSS VPWR VGND\"")
    w("MACROS:")
    origines = {}
    for m in plan["R"]:
        d = C.DOSSIER.get(m, m)
        gds, origines[m] = G.gds_macro(m, d, vlef, a.gds)
        if gds.startswith("dir::"):        # chemins relatifs au dossier de l'assemblage
            gds = "dir::" + os.path.normpath(os.path.join("../assemblage", gds[len("dir::"):]))
        lef = C.lef_macro(m, vlef)
        chemin, nc = G.lef_obs_peigne(m, lef)
        lx, ly = position(m)
        w(f"  {m}:")
        w(f"    lef:          # OBS peigne ({nc} couloirs TopMetal1)\n"
          f"      - dir::../assemblage/{chemin}")
        w(f"    gds:          # {origines[m]}\n      - {gds}")
        w(f"    vh:\n      - dir::../assemblage/src/bb/{m}.v")
        w("    lib:")
        for coin, nom in (("slow", "nom_slow_1p08V_125C"), ("typ", "nom_typ_1p20V_25C"),
                          ("fast", "nom_fast_1p32V_m40C")):
            w(f"      \"*_{coin}_*\":\n        - dir::../macros/{d}/vues/lib/{nom}.lib")
        w("    instances:")
        w(f"      \"{PREFIXE_INST}{G.INST[m]}\":\n        location: [{lx}, {ly}]\n        orientation: N")
    if not a.verif:
        w("RUN_LVS: false\nRUN_KLAYOUT_DRC: false\nRUN_MAGIC_STREAMOUT: false")
        w("RUN_MAGIC_DRC: false\nRUN_KLAYOUT_XOR: false")
    elif not a.drc_dans_flux:
        w("RUN_KLAYOUT_DRC: false")
    w("RUN_MAGIC_WRITE_LEF: false")

    sortie = os.path.join(ICI, f"config_puce_{a.plan}.yaml")
    open(sortie, "w").write("\n".join(L) + "\n")
    print(f"{sortie} : puce {DW} x {DH} um ({DW / 1000:.2f} x {DH / 1000:.2f} mm), "
          f"coeur [{OX}, {OY}] + {CW} x {CH}, periode {a.periode:g} ns")
    print(f"   antennes : RepairAntennas {'non' if a.sans_antennes else 'oui'}, diodes heuristiques "
          f"{'oui' if a.diodes else 'non'}, tours apres DRT {a.drt_antennes}")
    print(f"   placement : densite {a.densite} %, padding {a.padding}, zones molles {len(a.molle)}"
          + (" ; deplacees : " + ", ".join(f"{m} {d}" for m, d in decale.items()) if decale else "")
          + (f" ; marge de hold {a.marge_hold:g} ns" if a.marge_hold is not None else "")
          + (" ; SANS reparations apres le routage global" if a.sans_reparations_grt else
             " ; reparations apres le routage global"))
    print("   horloge : " + ("CTS seule (--sans-horloge)" if a.sans_horloge else
                             f"CTS puis TAHX.ReparerHorloge, {a.tours_horloge} tours, fils <= 1000 um"))
    print(f"   remplissage : " + (f"dense, ecart au metal {a.ecart_remplissage:g} um, origine "
                                  f"{a.origine_remplissage}, barres {a.barres_remplissage} um, Activ "
                                  + ("partout" if a.activ_partout else "hors du coeur")
                                  if a.remplissage == "dense" else "PDK"))
    print(f"   plots : " + ", ".join(f"{c} {nb}" for c, nb in n.items())
          + f" ; sautees : {', '.join(etapes + sans)}")
    for m in plan["R"]:
        print(f"   {PREFIXE_INST + G.INST[m]:42s} {str(list(position(m))):22s} GDS : {origines[m]}")
    for m in hors:
        print(f"   ATTENTION, hors des pistes : {m} {position(m)}")


if __name__ == "__main__":
    main()
