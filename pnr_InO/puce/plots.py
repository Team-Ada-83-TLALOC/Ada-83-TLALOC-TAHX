#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
# SPDX-License-Identifier: GPL-3.0-or-later
"""Plots de la puce TAHX (QFN64) : seule source du brochage.

Usage : pnr_InO/puce/plots.py [--md]
  ecrit src/tahx_puce.v : module tahx_puce, les 64 plots d'IHP (sg13cmos5l_io) autour
  de TAHX_SOC (u_soc) ; --md affiche en plus le brochage en Markdown.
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


if __name__ == "__main__":
    main()
