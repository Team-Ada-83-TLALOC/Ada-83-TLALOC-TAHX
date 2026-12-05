#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
# SPDX-License-Identifier: GPL-3.0-or-later
"""Plots de la puce TAHX (QFN64) : seule source du brochage.

Usage : pnr_InO/puce/plots.py [--md] [--bsr] [--bsdl]
  ecrit src/tahx_puce.v : module tahx_puce, les 64 plots d'IHP (sg13cmos5l_io) autour
  de TAHX_SOC (u_soc) ; --md affiche en plus le brochage en Markdown.
  --bsr  : registre de balayage des plots (4 decembre) : ecrit
           vhdl_SoC/S14a_SOC_BSR_TABLE.vhd (table des cellules) et
           vhdl_SoC/S15_TAHX_SOC.vhd (TAHX_SOC = TAHX_SOC_NOYAU + SOC_BSR) ;
  --bsdl : ecrit tahx_puce.bsdl (description du TAP et du BSR pour les outils de test).
  Ordre de la chaine : ORDRE_BSR (tour des plots depuis TDI jusqu'a TDO).
generer_puce.py lit COTES (listes PAD_SOUTH / EAST / NORTH / WEST de LibreLane).

Ordre de chaque cote : comme OpenROAD (place_pad, coordonnee croissante le long de la
rangee) : de gauche a droite au sud et au nord, de bas en haut a l'est et a l'ouest.
LibreLane (pad_cfg.tcl) repartit les plots d'un cote a pas constant, coins exclus.

Brochage propose (ARCHI_SOC_TAHX.md § 7) : 16 plots par cote, comme les 16 contacts
d'un cote du QFN64 ; xSPI A a l'ouest, xSPI B au sud, peripheriques et debogage a
l'est, horloge, RESET et GPIO0-3 au nord, avec la plus grande part des alimentations.
44 signaux, 20 alimentations (5 VDD, 5 VSS coeur 1,2 V ; 5 IOVDD, 5 IOVSS plots 3,3 V),
reserve 0.

Cellules (sg13cmos5l_io, 80 x 180 um) :
  in    IOPadIn            p2c -> entree de TAHX_SOC
  out   IOPadOut<I>        c2p <- sortie
  tri   IOPadTriOut<I>     c2p <- sortie, c2p_en <- validation (1 : pilote)
  bidir IOPadInOut<I>      c2p, c2p_en, p2c -> entree (vide : p2c non relie)
  VDD, VSS, IOVDD, IOVSS : IOPadVdd, IOPadVss, IOPadIOVdd, IOPadIOVss
Courants : 16 mA pour xSPI (lignes rapides, charge d'une ou deux memoires), 30 mA pour
I2C (Fast-mode Plus : 20 mA a 0,4 V), 4 mA pour les signaux lents (UART, GPIO, TDO).
Sorties de TAHX_SOC sans plot : I2C_RAPPEL_o (pas de rappel commandable dans les plots
d'IHP : rappels I2C sur la carte, a revoir pour I3C). DQS (RWDS) est bidirectionnel :
masque d'ecriture en sortie, latence variable des PSRAM en entree (XA_DQS_i, XB_DQS_i,
21 novembre). Un plot bidirectionnel sans entree dans TAHX_SOC aurait sa sortie p2c
sur un fil garde nc_<plot>_p2c (Checker.DisconnectedPins) ; il n'y en a plus.
"""
import os
import sys

ICI = os.path.dirname(os.path.abspath(__file__))
PREFIXE = "sg13cmos5l_"
ALIM = {"VDD": "IOPadVdd", "VSS": "IOPadVss", "IOVDD": "IOPadIOVdd", "IOVSS": "IOPadIOVss"}


def S(nom, genre, sortie=None, valid=None, entree=None, courant=None):
    """Plot de signal : nom de la broche, genre (in, out, tri, bidir), ports de TAHX_SOC."""
    return {"nom": nom, "genre": genre, "c2p": sortie, "c2p_en": valid, "p2c": entree,
            "courant": courant}


def xspi(p, cote):
    """Plots d'un port xSPI (p = A ou B) : {nom: plot}."""
    d = {f"X{p}_SCLK": S(f"X{p}_SCLK", "tri", f"X{p}_SCLK_o", f"X{p}_SCLK_OE_o", courant=16),
         f"X{p}_DQS": S(f"X{p}_DQS", "bidir", f"X{p}_DQS_o", f"X{p}_DQS_OE_o", f"X{p}_DQS_i", 16),
         f"MEM_RESET_{p}_N": S(f"MEM_RESET_{p}_N", "tri", f"MEM_RESET_{p}_N_o", "MEM_RESET_OE_o",
                               courant=4)}
    for i in range(2):
        d[f"X{p}_CS{i}_N"] = S(f"X{p}_CS{i}_N", "tri", f"X{p}_CS_N_o[{i}]", f"X{p}_CS_OE_o", courant=16)
    for i in range(8):
        d[f"X{p}_DQ{i}"] = S(f"X{p}_DQ{i}", "bidir", f"X{p}_DQ_o[{i}]", f"X{p}_DQ_OE_o[{i}]",
                             f"X{p}_DQ_i[{i}]", 16)
    return d


SIG = {}
SIG.update(xspi("A", "O"))
SIG.update(xspi("B", "S"))
SIG.update({
    "CLK": S("CLK", "in", entree="CLK_i"),
    "RESET": S("RESET", "in", entree="RESET_i"),
    "UART_TX": S("UART_TX", "out", "UART_TX_o", courant=4),
    "UART_RX": S("UART_RX", "in", entree="UART_RX_i"),
    "SCL": S("SCL", "bidir", "SCL_o", "SCL_OE_o", "SCL_i", 30),
    "SDA": S("SDA", "bidir", "SDA_o", "SDA_OE_o", "SDA_i", 30),
    "TCK": S("TCK", "in", entree="TCK_i"),
    "TMS": S("TMS", "in", entree="TMS_i"),
    "TDI": S("TDI", "in", entree="TDI_i"),
    "TDO": S("TDO", "tri", "TDO_o", "TDO_OE_o", courant=4),
})
for i in range(8):
    SIG[f"GPIO{i}"] = S(f"GPIO{i}", "bidir", f"GPIO_o[{i}]", f"GPIO_OE_o[{i}]", f"GPIO_i[{i}]", 4)

# brochage : noms de signaux ou d'alimentations, dans l'ordre de place_pad (voir en-tete)
COTES = {
    "WEST": ["MEM_RESET_A_N", "XA_CS1_N", "XA_CS0_N", "XA_DQ0", "XA_DQ1", "XA_DQ2", "XA_DQ3",
             "IOVSS", "IOVDD", "XA_SCLK", "XA_DQS", "XA_DQ4", "XA_DQ5", "XA_DQ6", "XA_DQ7", "VDD"],
    "SOUTH": ["VSS", "XB_DQ7", "XB_DQ6", "XB_DQ5", "XB_DQ4", "XB_DQS", "XB_SCLK", "IOVDD", "IOVSS",
              "XB_DQ3", "XB_DQ2", "XB_DQ1", "XB_DQ0", "XB_CS0_N", "XB_CS1_N", "MEM_RESET_B_N"],
    "EAST": ["UART_TX", "UART_RX", "SCL", "SDA", "VDD", "VSS", "GPIO4", "GPIO5", "IOVDD", "IOVSS",
             "GPIO6", "GPIO7", "TCK", "TMS", "TDI", "TDO"],
    "NORTH": ["VDD", "VSS", "GPIO0", "GPIO1", "IOVDD", "IOVSS", "VDD", "VSS", "CLK", "RESET",
              "IOVDD", "IOVSS", "GPIO2", "GPIO3", "VDD", "VSS"],
}
# sorties de TAHX_SOC laissees sans plot (voir l'en-tete)
SANS_PLOT = ["I2C_RAPPEL_o"]


def cellule(p):
    if isinstance(p, str):
        return PREFIXE + ALIM[p]
    base = {"in": "IOPadIn", "out": "IOPadOut%dmA", "tri": "IOPadTriOut%dmA",
            "bidir": "IOPadInOut%dmA"}[p["genre"]]
    return PREFIXE + (base % p["courant"] if "%" in base else base)


def plots():
    """[(cote, rang, nom, instance, cellule, plot ou None)] ; noms d'instance uniques."""
    res, vus, nalim = [], set(), {}
    for cote, noms in COTES.items():
        for k, n in enumerate(noms):
            if n in ALIM:
                nalim[n] = nalim.get(n, 0) + 1
                inst = f"p_{n.lower()}_{nalim[n]}"
                res.append((cote, k, n, inst, cellule(n), None))
            else:
                if n in vus:
                    sys.exit(f"plot {n} place deux fois")
                vus.add(n)
                res.append((cote, k, n, "p_" + n.lower(), cellule(SIG[n]), SIG[n]))
    manquants = sorted(set(SIG) - vus)
    if manquants:
        sys.exit("signaux sans plot : " + ", ".join(manquants))
    return res


def pad_lists():
    """{PAD_SOUTH: [instances], ...} pour LibreLane."""
    d = {f"PAD_{c}": [] for c in COTES}
    for cote, _, _, inst, _, _ in plots():
        d[f"PAD_{cote}"].append(inst)
    return d


def ecrire_verilog(chemin):
    P = plots()
    L = ["// Puce TAHX : plots sg13cmos5l_io autour de TAHX_SOC.",
         "// Ecrit par pnr_InO/puce/plots.py (brochage : COTES) ; ne pas modifier a la main.",
         "`default_nettype none", "", "module tahx_puce ("]
    ports = ["`ifdef USE_POWER_PINS", "   inout wire VDD,", "   inout wire VSS,",
             "   inout wire IOVDD,", "   inout wire IOVSS,", "`endif"]
    sig = [p for p in P if p[5] is not None]
    for i, (_, _, n, _, _, _) in enumerate(sig):
        ports.append(f"   inout wire {n}" + ("," if i < len(sig) - 1 else ""))
    L += ports + [");", ""]
    alim = ["`ifdef USE_POWER_PINS",
            "      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS),", "`endif"]
    # un fil par port (bit) de TAHX_SOC : une validation peut servir a plusieurs plots
    # (XA_CS_OE_o pour CS0# et CS1#, MEM_RESET_OE_o pour les deux MEM_RESET#)
    fils = {}
    for _, _, n, inst, cel, p in P:
        if p is None:
            continue
        for b in ("c2p", "c2p_en", "p2c"):
            if p[b]:
                fils[p[b]] = "s_" + p[b].lower().replace("[", "_").replace("]", "")
    for f in sorted(set(fils.values())):
        L.append(f"   wire {f};")
    # sortie p2c d'un plot bidirectionnel sans entree dans TAHX_SOC (DQS) : fil garde,
    # sans charge. Sinon le plot n'a aucune sortie reliee et le controle des broches
    # deconnectees de LibreLane (Checker.DisconnectedPins) le compte comme critique.
    nc = {n: f"nc_{n.lower()}_p2c" for _, _, n, _, _, p in P
          if p is not None and p["genre"] == "bidir" and not p["p2c"]}
    for f in nc.values():
        L.append(f"   (* keep *) wire {f};")
    L.append("")
    for cote, k, n, inst, cel, p in P:
        if p is None:
            L.append(f"   (* keep *)")
            L.append(f"   {cel} {inst} (  // {cote} {k}")
            L.append("`ifdef USE_POWER_PINS")
            L.append("      .vdd(VDD), .vss(VSS), .iovdd(IOVDD), .iovss(IOVSS)")
            L.append("`endif")
            L.append("   );")
            continue
        L.append(f"   {cel} {inst} (  // {cote} {k}")
        L += alim
        c = []
        for b in ("c2p", "c2p_en", "p2c"):
            if p["genre"] == "in" and b != "p2c":
                continue
            if p["genre"] in ("out",) and b != "c2p":
                continue
            if p["genre"] == "tri" and b == "p2c":
                continue
            c.append(f".{b}({fils[p[b]] if p[b] else nc.get(n, '')})")
        c.append(f".pad({n})")
        L.append("      " + ", ".join(c))
        L.append("   );")
    L += ["", "   TAHX_SOC u_soc ("]
    # ports de TAHX_SOC : regroupes par port (bits) ; sans plot : laisses ouverts
    groupes = {}
    for port, fil in fils.items():
        base, _, bit = port.partition("[")
        groupes.setdefault(base, {})[int(bit[:-1]) if bit else None] = fil
    lignes = []
    for base in sorted(groupes):
        g = groupes[base]
        if None in g:
            lignes.append(f"      .{base}({g[None]})")
        else:
            n = max(g) + 1
            if sorted(g) != list(range(n)):
                sys.exit(f"bits manquants pour {base}")
            lignes.append(f"      .{base}({{" + ", ".join(g[i] for i in reversed(range(n))) + "})")
    for s in SANS_PLOT:
        lignes.append(f"      .{s}()")
    L.append(",\n".join(lignes))
    L += ["   );", "", "endmodule", ""]
    open(chemin, "w").write("\n".join(L))


# ------------------------------------------------------------------ balayage des plots
# Tour des plots de signal depuis TDI jusqu'a TDO (sens inverse des aiguilles d'une
# montre, vu de dessus) : TDI et TDO sont voisins, en haut de l'est ; la chaine part vers
# le nord (de droite a gauche), descend l'ouest, longe le sud (de gauche a droite) et
# remonte l'est jusqu'a GPIO7, voisin de TCK. Les plots JTAG n'ont pas de cellule.
JTAG = ("TCK", "TMS", "TDI", "TDO")


def ordre_bsr():
    tour = (list(reversed(COTES["NORTH"])) + list(reversed(COTES["WEST"])) + COTES["SOUTH"]
            + COTES["EAST"])
    return [n for n in tour if n in SIG and n not in JTAG]


def cellules_bsr():
    """(plots, cellules) : plots dans l'ordre de la chaine (indice p) ; cellules
    [(numero, genre, plot, fonction BSDL, cellule de controle)], numero 0 = pres de TDO."""
    pl = ordre_bsr()
    seq, ctl_de = [], {}
    for p, n in enumerate(pl):
        s = SIG[n]
        g = s["genre"]
        if g in ("tri", "bidir"):
            if s["c2p_en"] not in ctl_de:
                ctl_de[s["c2p_en"]] = len(seq)
                seq.append(["CONTROLE", p, "control", None])
            seq.append(["SORTIE", p, "output3", ctl_de[s["c2p_en"]]])
        if g == "out":
            seq.append(["SORTIE", p, "output2", None])
        if g in ("in", "bidir"):
            seq.append(["ENTREE", p, "clock" if n == "CLK" else "input", None])
    L = len(seq)
    num = lambda k: L - 1 - k
    cel = []
    for k, (g, p, fn, c) in enumerate(seq):
        cel.append((num(k), g, p, fn, None if c is None else num(c)))
    return pl, sorted(cel)


def vhdl_nom(port):
    base, _, bit = port.partition("[")
    return f"{base}({bit[:-1]})" if bit else base


def ecrire_bsr():
    pl, cel = cellules_bsr()
    racine = os.path.dirname(os.path.dirname(ICI))
    entete = ["library ieee;", "use ieee.std_logic_1164.all;",
              "-" * 120, "-- SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO",
              "-- SPDX-License-Identifier: GPL-3.0-or-later", "-" * 120,
              "-- Ecrit par pnr_InO/puce/plots.py --bsr (brochage : COTES, chaine : ORDRE_BSR) ;",
              "-- ne pas modifier a la main.", "--"]
    sortie = {p: -1 for p in range(len(pl))}
    ctl = {p: -1 for p in range(len(pl))}
    for n, g, p, fn, c in cel:
        if g == "SORTIE":
            sortie[p] = n
            if c is not None:
                ctl[p] = c
    # validation sans cellule de sortie : n'existe pas ici (tri et bidir ont les deux)
    T = entete + ["package SOC_BSR_TABLE is", "",
                  f"   constant BSR_NB_PLOTS : natural := {len(pl)};",
                  f"   constant BSR_LONGUEUR : natural := {len(cel)};", "",
                  "   type bsr_genre_t is ( CEL_ENTREE, CEL_SORTIE, CEL_CONTROLE );",
                  "   type bsr_genres_t is array( natural range <> ) of bsr_genre_t;",
                  "   type bsr_index_t is array( natural range <> ) of integer;", "",
                  "   -- plots de signal, dans l'ordre de la chaine (de TDI vers TDO)"]
    for p, n in enumerate(pl):
        T.append(f"   constant P_{n:16s}: natural := {p};")
    T += ["", "   -- cellules, 0 = la plus proche de TDO : genre, plot",
          "   constant BSR_GENRE : bsr_genres_t( 0 to BSR_LONGUEUR - 1 ) := ("]
    T.append(",\n".join(f"      {n:3d} => CEL_{g}" for n, g, p, fn, c in cel))
    T += ["   );", "   constant BSR_PLOT : bsr_index_t( 0 to BSR_LONGUEUR - 1 ) := ("]
    T.append(",\n".join(f"      {n:3d} => P_{pl[p]}" for n, g, p, fn, c in cel))
    T += ["   );", "   -- par plot : cellule de sortie, cellule de controle (-1 : aucune)",
          "   constant PLOT_SORTIE : bsr_index_t( 0 to BSR_NB_PLOTS - 1 ) := ("]
    T.append(",\n".join(f"      P_{pl[p]} => {sortie[p]}" for p in range(len(pl))))
    T += ["   );", "   constant PLOT_CONTROLE : bsr_index_t( 0 to BSR_NB_PLOTS - 1 ) := ("]
    T.append(",\n".join(f"      P_{pl[p]} => {ctl[p]}" for p in range(len(pl))))
    T += ["   );", "", "end package SOC_BSR_TABLE;", ""]
    open(os.path.join(racine, "vhdl_SoC", "S14a_SOC_BSR_TABLE.vhd"), "w").write("\n".join(T))

    # TAHX_SOC : ports de TAHX_SOC_NOYAU sans BSR_*
    src = open(os.path.join(racine, "vhdl_SoC", "S13_TAHX_SOC.vhd")).read()
    i = src.index("entity TAHX_SOC_NOYAU is")
    ent = src[i:src.index("end entity TAHX_SOC_NOYAU;", i)]
    gen = ent[ent.index("generic ("):ent.index("port (")].rstrip()
    corps = ent[ent.index("port (") + len("port ("):ent.rindex(");")]
    decl, ports = [], {}
    for l in corps.split("\n"):
        m = l.split("--")[0].strip()
        if not m or m.startswith("BSR_"):
            continue
        nom, _, reste = m.partition(":")
        reste = reste.strip().rstrip(";").strip()
        sens, _, typ = reste.partition(" ")
        ports[nom.strip()] = (sens, typ.strip())
        decl.append(f"      {nom.strip():15s}: {reste}")
    gnoms = [g.split(":")[0].strip() for g in gen[gen.index("(") + 1:gen.rindex(")")].split("\n")
             if ":" in g.split("--")[0]]
    # ports passes par le BSR
    par_bsr = set()
    for n in pl:
        for b in ("c2p", "c2p_en", "p2c"):
            if SIG[n][b]:
                par_bsr.add(SIG[n][b].partition("[")[0])
    W = entete[:2] + ["use ieee.numeric_std.all;"] + entete[2:] + [
        "use work.TAHX_1_ISA.all;", "use work.SOC_TYPES.all;", "use work.SOC_BSR_TABLE.all;", "",
        "        " + "-" * 80,
        "        -- TAHX_SOC : sommet du SoC = TAHX_SOC_NOYAU (S13_TAHX_SOC.vhd) entoure du",
        "        --   registre de balayage des plots SOC_BSR (S14_SOC_BSR.vhd), entre les",
        "        --   triplets (sortie, validation, entree) du noyau et les ports, qui vont aux",
        "        --   plots (pnr_InO/puce/src/tahx_puce.v). Memes ports qu'avant le BSR.",
        "        --   Les plots JTAG et I2C_RAPPEL_o (sans plot) ne passent pas par le BSR.",
        "        " + "-" * 80, "",
        "entity TAHX_SOC is", "   " + gen.replace("\n", "\n   ").strip(), "   port ("]
    W.append(";\n".join(decl))
    W += ["   );", "end entity TAHX_SOC;", "", "architecture STRUCTURE of TAHX_SOC is", ""]
    for nom in sorted(par_bsr):
        sens, typ = ports[nom]
        W.append(f"   signal n_{nom:15s}: {typ.split(':=')[0].strip()};")
    W += ["   signal c_o, c_oe, c_i, p_o, p_oe, p_i : std_logic_vector( 0 to BSR_NB_PLOTS - 1 );",
          "   signal bsr_extest, bsr_capture, bsr_shift, bsr_update, bsr_tdo : std_logic;", "",
          "begin", "", "   U_NOYAU : entity work.TAHX_SOC_NOYAU",
          "      generic map ( " + ", ".join(f"{g} => {g}" for g in gnoms) + " )", "      port map ("]
    pm = []
    for nom in ports:
        pm.append(f"         {nom} => " + (f"n_{nom}" if nom in par_bsr else nom))
    pm += ["         BSR_EXTEST_o => bsr_extest", "         BSR_CAPTURE_o => bsr_capture",
           "         BSR_SHIFT_o => bsr_shift", "         BSR_UPDATE_o => bsr_update",
           "         BSR_TDO_i => bsr_tdo"]
    W.append(",\n".join(pm))
    W += ["      );", "", "   U_BSR : entity work.SOC_BSR", "      port map (",
          "         TCK_i => TCK_i, RESET_i => RESET_i, TDI_i => TDI_i, TDO_o => bsr_tdo,",
          "         EXTEST_i => bsr_extest, CAPTURE_i => bsr_capture, SHIFT_i => bsr_shift,",
          "         UPDATE_i => bsr_update,",
          "         C_O_i => c_o, C_OE_i => c_oe, C_I_o => c_i, P_O_o => p_o, P_OE_o => p_oe,",
          "         P_I_i => p_i );", "", "   -- correspondance plots <-> ports"]
    vus_oe = set()
    for p, n in enumerate(pl):
        s = SIG[n]
        g = s["genre"]
        P = f"P_{n}"
        L = [f"   -- {n} ({g})"]
        if s["c2p"]:
            L += [f"   c_o( {P} ) <= n_{vhdl_nom(s['c2p'])};", f"   {vhdl_nom(s['c2p'])} <= p_o( {P} );"]
        else:
            L.append(f"   c_o( {P} ) <= '0';")
        if s["c2p_en"]:
            L.append(f"   c_oe( {P} ) <= n_{vhdl_nom(s['c2p_en'])};")
            if s["c2p_en"] not in vus_oe:                       # validation partagee : une fois
                vus_oe.add(s["c2p_en"])
                L.append(f"   {vhdl_nom(s['c2p_en'])} <= p_oe( {P} );")
        else:
            L.append(f"   c_oe( {P} ) <= '1';" if g == "out" else f"   c_oe( {P} ) <= '0';")
        if s["p2c"]:
            L += [f"   p_i( {P} ) <= {vhdl_nom(s['p2c'])};", f"   n_{vhdl_nom(s['p2c'])} <= c_i( {P} );"]
        else:
            L.append(f"   p_i( {P} ) <= '0';")
        W += L
    W += ["", "end architecture STRUCTURE;", ""]
    open(os.path.join(racine, "vhdl_SoC", "S15_TAHX_SOC.vhd"), "w").write("\n".join(W))
    print(f"BSR : {len(pl)} plots, {len(cel)} cellules ; vhdl_SoC/S14a_SOC_BSR_TABLE.vhd, "
          "vhdl_SoC/S15_TAHX_SOC.vhd")


# broches du QFN64 : hypothese de cablage direct, plot k d'un cote -> broche ; broche 1 en
# haut de l'ouest, sens inverse des aiguilles d'une montre (ouest de haut en bas, sud de
# gauche a droite, est de bas en haut, nord de droite a gauche). A CONFIRMER avec le
# schema de cablage d'IHP.
def broche(cote, k):
    return {"WEST": 16 - k, "SOUTH": 17 + k, "EAST": 33 + k, "NORTH": 64 - k}[cote]


def ecrire_bsdl(chemin, idcode="0001" "1010110110101000" "00110000000" "1"):
    pl, cel = cellules_bsr()
    P = plots()
    pin = {}
    alim = {}
    for cote, k, n, inst, c, p in P:
        if p is None:
            alim.setdefault(n, []).append(broche(cote, k))
        else:
            pin[n] = broche(cote, k)
    sens = {"in": "in", "out": "out", "tri": "out", "bidir": "inout"}
    L = ["-- tahx_puce.bsdl : TAHX_SOC (QFN64), ecrit par pnr_InO/puce/plots.py --bsdl.",
         "-- Brochage du boitier : HYPOTHESE (plots.py, broche()) a confirmer avec le schema",
         "-- de cablage d'IHP. IDCODE : champ fabricant provisoire (pas de code JEDEC).",
         "-- RESET (actif haut) remet le TAP a zero : COMPLIANCE_PATTERNS.", "",
         "entity tahx_puce is", "", '   generic (PHYSICAL_PIN_MAP : string := "QFN64");', "",
         "   port ("]
    ports = [f"      {n:14s}: {sens[SIG[n]['genre']]:6s} bit" for n in sorted(pin)]
    ports += [f"      {n:14s}: linkage bit_vector(1 to {len(v)})" for n, v in sorted(alim.items())]
    L.append(";\n".join(ports))
    L += ["   );", "", "   use STD_1149_1_2001.all;", "",
          '   attribute COMPONENT_CONFORMANCE of tahx_puce : entity is "STD_1149_1_2001";',
          "   attribute PIN_MAP of tahx_puce : entity is PHYSICAL_PIN_MAP;", "",
          "   constant QFN64 : PIN_MAP_STRING :="]
    m = [f"{n}:{pin[n]}" for n in sorted(pin)]
    m += [f"{n}:(" + ",".join(str(x) for x in v) + ")" for n, v in sorted(alim.items())]
    L.append("      " + " &\n      ".join(f'"{x}' + ("," if i < len(m) - 1 else "") + '"'
                                          for i, x in enumerate(m)) + ";")
    L += ["", "   attribute TAP_SCAN_IN    of TDI : signal is true;",
          "   attribute TAP_SCAN_OUT   of TDO : signal is true;",
          "   attribute TAP_SCAN_MODE  of TMS : signal is true;",
          "   attribute TAP_SCAN_CLOCK of TCK : signal is (10.0e6, BOTH);", "",
          '   attribute COMPLIANCE_PATTERNS of tahx_puce : entity is "(RESET) (0)";', "",
          "   attribute INSTRUCTION_LENGTH of tahx_puce : entity is 4;",
          "   attribute INSTRUCTION_OPCODE of tahx_puce : entity is",
          '      "EXTEST      (0000), " &', '      "IDCODE      (0001), " &',
          '      "SAMPLE      (0010), " &', '      "PRELOAD     (0010), " &',
          '      "DBG_CONTROL (1000), " &', '      "DBG_ADDRESS (1001), " &',
          '      "DBG_DATA    (1010), " &', '      "DBG_STATUS  (1011), " &',
          '      "BYPASS      (1111, 0011, 0100, 0101, 0110, 0111, 1100, 1101, 1110)";',
          '   attribute INSTRUCTION_CAPTURE of tahx_puce : entity is "0001";',
          '   attribute INSTRUCTION_PRIVATE of tahx_puce : entity is',
          '      "DBG_CONTROL, DBG_ADDRESS, DBG_DATA, DBG_STATUS";', "",
          "   attribute IDCODE_REGISTER of tahx_puce : entity is",
          f'      "{idcode[0:4]}" &  -- version', f'      "{idcode[4:20]}" &  -- piece',
          f'      "{idcode[20:31]}" &  -- fabricant (provisoire)', f'      "{idcode[31]}";', "",
          "   attribute REGISTER_ACCESS of tahx_puce : entity is",
          '      "BOUNDARY (EXTEST, SAMPLE, PRELOAD), " &',
          '      "DEVICE_ID (IDCODE), " &', '      "BYPASS (BYPASS)";', "",
          f"   attribute BOUNDARY_LENGTH of tahx_puce : entity is {len(cel)};",
          "   attribute BOUNDARY_REGISTER of tahx_puce : entity is",
          "   -- num  cellule  port  fonction  sure  [controle  inactif  etat]"]
    lig = []
    for n, g, p, fn, c in cel:
        nom = pl[p]
        if g == "CONTROLE":
            lig.append(f"{n:4d} (BC_1, *, control, 0)")
        elif g == "SORTIE" and fn == "output3":
            lig.append(f"{n:4d} (BC_1, {nom}, output3, X, {c}, 0, Z)")
        elif g == "SORTIE":
            lig.append(f"{n:4d} (BC_1, {nom}, output2, X)")
        else:
            lig.append(f"{n:4d} (BC_4, {nom}, {fn}, X)")
    L.append(" &\n".join(f'      "{x}' + ("," if i < len(lig) - 1 else "") + '"'
                          for i, x in enumerate(lig)) + ";")
    L += ["", "end tahx_puce;", ""]
    open(chemin, "w").write("\n".join(L))
    print(f"{chemin} : {len(cel)} cellules")


def verifier_bsdl(chemin):
    """Controle de coherence du BSDL ecrit (sans outil BSDL) : numeros contigus, cellules
    de controle des sorties a trois etats, une cellule au moins par broche de signal hors
    JTAG et du bon genre, les 64 broches du boitier une fois chacune."""
    import re
    t = open(chemin).read()
    L = int(re.search(r"BOUNDARY_LENGTH of tahx_puce : entity is (\d+)", t).group(1))
    cel = re.findall(r'"\s*(\d+) \((BC_\d), ([\w*]+), (\w+), (\w)(?:, (\d+), (\d), (\w))?\)', t)
    assert [int(c[0]) for c in cel] == list(range(L)), "BSDL : numeros de cellules"
    par_num = {int(c[0]): c for c in cel}
    for c in cel:
        if c[3] == "output3":
            assert par_num[int(c[5])][3] == "control", f"BSDL : controle de {c}"
    ports = dict(re.findall(r"^\s+(\w+)\s+: (in|out|inout)\s+bit;?$", t, re.M))
    for p, sens in ports.items():
        if p in JTAG:
            continue
        f = {c[3] for c in cel if c[2] == p}
        attendu = {"inout": [{"input", "output3"}], "in": [{"input"}, {"clock"}],
                   "out": [{"output2"}, {"output3"}]}[sens]
        assert f in attendu, f"BSDL : cellules de {p} : {f}"
    broches = []
    for _, v in re.findall(r'"(\w+):(\([\d,]+\)|\d+)', t):
        broches += [int(x) for x in v.strip("()").split(",")]
    assert sorted(broches) == list(range(1, 65)), "BSDL : broches du boitier"
    print(f"{chemin} : coherent ({L} cellules, {len(ports)} ports de signal, 64 broches)")


def markdown():
    print("| cote | rang | broche | cellule | TAHX_SOC |\n|---|---|---|---|---|")
    for cote, k, n, inst, cel, p in plots():
        ports = "" if p is None else ", ".join(x for x in (p["c2p"], p["c2p_en"], p["p2c"]) if x)
        print(f"| {cote} | {k} | {n} | {cel[len(PREFIXE):]} | {ports} |")


def main():
    P = plots()
    chemin = os.path.join(ICI, "src", "tahx_puce.v")
    os.makedirs(os.path.dirname(chemin), exist_ok=True)
    ecrire_verilog(chemin)
    nsig = sum(1 for p in P if p[5] is not None)
    comptes = {}
    for _, _, n, _, _, p in P:
        if p is None:
            comptes[n] = comptes.get(n, 0) + 1
    print(f"{chemin} : {len(P)} plots, {nsig} signaux, alimentations "
          + ", ".join(f"{n} {comptes.get(n, 0)}" for n in ALIM))
    for c, noms in COTES.items():
        print(f"   {c:5s} {len(noms):2d} : {' '.join(noms)}")
    if "--md" in sys.argv:
        markdown()
    if "--bsr" in sys.argv:
        ecrire_bsr()
    if "--bsdl" in sys.argv:
        ecrire_bsdl(os.path.join(ICI, "tahx_puce.bsdl"))
        verifier_bsdl(os.path.join(ICI, "tahx_puce.bsdl"))


if __name__ == "__main__":
    main()
