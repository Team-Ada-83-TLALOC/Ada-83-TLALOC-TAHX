#!/usr/bin/env python3
"""Budget d'E/S xSPI de la puce : SDC avec horloge generee sur SCLK, pente de SCLK, marges.

Usage (depuis pnr_InO/puce) :
  python3 budget_xspi/budget_xspi.py sdc [--memoires budget_xspi/memoires.json]
      ecrit tahx_puce_xspi.sdc : tahx_puce.sdc dont la partie xSPI (contraintes
      provisoires depuis clk_ext, faux chemins sur SCLK et sur le maintien) est
      remplacee par le budget : SCLK horloge generee sur le port (CLK / 2, fronts
      descendants), DQ / DQS / CS# contraints par rapport a ses deux fronts avec les
      temps des memoires et de la carte, charges des plots, groupes de chemins.
  python3 budget_xspi/budget_xspi.py pente [--pdk $PDK_ROOT]
      charges des plots, et pente de SCLK au plot (bibliotheque des plots d'IHP, coin
      lent et typique) comparee a l'exigence des memoires (sans tampon sur la carte).
  python3 budget_xspi/budget_xspi.py marges runs/<run>/<NN>-openroad-stapostpnr [--periode 31.25]
      lit les rapports report_checks (*.rpt) de chaque coin (STA lancee avec tahx_puce_xspi.sdc) et
      donne, par port et par coin, la pire marge des sorties (vues par la memoire) et
      des entrees (prises au front descendant : SAMPLE = 1 ; au front montant :
      SAMPLE = 0, et SAMPLE = 2 = un cycle de plus), puis les valeurs de SAMPLE sures.

Modele (ARCHI § 4.4, NOTE_AVANT_FABRICATION_TAHX.md § 1) : DQ change au front montant
de CLK, SCLK bascule au front descendant (bascule sclk_f du PHY) : la memoire prend
chaque octet T/2 apres son changement. En lecture, l'octet pose apres un front de SCLK
est echantillonne selon SAMPLE (0 : front montant suivant de CLK, 1 : front descendant
suivant, 2 : front montant d'apres). La carte : piste_min / piste_max sur chaque fil,
tampon de SCLK (tpd min / max) si tampon_sclk.
Sorties, vues par la memoire (SCLK y arrive avec le retard de carte s) :
  set_output_delay -max = max(tIS ; tCSS) + piste_max - s_min
  set_output_delay -min = piste_min - s_max - max(tIH ; tCSH)
Entrees : set_input_delay -max = s_max + tCLQV + piste_max ; -min = s_min + tCLQX + piste_min.
"""
import argparse, datetime, json, os, re, sys

ICI = os.path.dirname(os.path.abspath(__file__))
PUCE = os.path.dirname(ICI)
DEBUT_XSPI = "# xSPI : synchrones de clk"
FIN_XSPI = "# sorties lentes"
CAP_MAX_16MA = 20.0                     # max_capacitance du plot 16 mA (bibliotheque d'IHP)


def charger(chemin):
    d = json.load(open(chemin))
    for p, sel in d["ports"].items():
        for cs, m in sel.items():
            if m is not None and m not in d["memoires"]:
                sys.exit(f"port {p} {cs} : memoire inconnue {m}")
    return d


def memoires_port(d, p):
    return [(cs, d["memoires"][m], m) for cs, m in sorted(d["ports"][p].items()) if m]


def retard_sclk(c):
    """Retard de carte de SCLK (min, max) : piste, plus le tampon s'il y en a un."""
    if c["tampon_sclk"]:
        return c["tampon_tpd_min"] + c["piste_min"], c["tampon_tpd_max"] + c["piste_max"]
    return c["piste_min"], c["piste_max"]


def budget_port(d, p):
    c = d["carte"]
    mems = memoires_port(d, p)
    if not mems:
        return None
    s_min, s_max = retard_sclk(c)
    tis = max(m["tIS"] for _, m, _ in mems)
    tih = max(m["tIH"] for _, m, _ in mems)
    tcss = max(m["tCSS"] for _, m, _ in mems)
    tcsh = max(m["tCSH"] for _, m, _ in mems)
    b = {
        "mems": mems,
        "dq_max": tis + c["piste_max"] - s_min,
        "dq_min": c["piste_min"] - s_max - tih,
        "cs_max": tcss + c["piste_max"] - s_min,
        "cs_min": c["piste_min"] - s_max - tcsh,
        "in_max": s_max + max(m["tCLQV"] for _, m, _ in mems) + c["piste_max"],
        "in_min": s_min + min(m["tCLQX"] for _, m, _ in mems) + c["piste_min"],
        "C_dq": sum(m["C_dq"] for _, m, _ in mems) + c["C_piste"],
        "C_cs": {cs: m["C_cs"] + c["C_piste"] for cs, m, _ in mems},
        "C_sclk": (c["tampon_C_entree"] if c["tampon_sclk"]
                   else sum(m["C_horloge"] for _, m, _ in mems)) + c["C_piste"],
        "pente": max([m["pente_horloge_min"] or 0 for _, m, _ in mems]
                     + [m.get("pente_horloge_min_sdr") or 0 for _, m, _ in mems]),
    }
    return b


# ------------------------------------------------------------------------------- sdc
def bloc_sdc(d, source):
    t = datetime.date.today().isoformat()
    L = [DEBUT_XSPI.replace("synchrones de clk", "budget d'E/S (horloge generee sur SCLK)"),
         f"# Genere par budget_xspi/budget_xspi.py le {t} depuis {os.path.relpath(source, PUCE)}.",
         "# SCLK : horloge generee sur le port, CLK / 2 depuis les fronts descendants (bascule",
         "# sclk_f du PHY, octal DTR) ; sa latence (arbre, bascule, plot sous sa charge) est",
         "# calculee par la STA. DQ, DQS, CS# : contraints par rapport aux deux fronts de SCLK",
         "# avec les temps des memoires et de la carte ; entrees prises par clk.",
         "# Le mode SPI 1S du demarrage (SCLK par sclk_s, CLK / 4) n'est pas couvert ici.",
         "# Groupes de chemins : xspi_<P>_sorties, xspi_<P>_entrees_desc (SAMPLE = 1),",
         "# xspi_<P>_entrees_mont (SAMPLE = 0 ; SAMPLE = 2 : un cycle de plus).",
         "set xspi_horloges [list]"]
    c = d["carte"]
    L.append(f"# carte : tampon sur SCLK {'oui' if c['tampon_sclk'] else 'non'}"
             + (f" ({c['tampon_tpd_min']} a {c['tampon_tpd_max']} ns)" if c["tampon_sclk"] else "")
             + f", pistes {c['piste_min']} a {c['piste_max']} ns, {c['C_piste']} pF")
    for p in sorted(d["ports"]):
        b = budget_port(d, p)
        X = "X" + p
        if b is None:
            L.append(f"# port {p} : aucune memoire ; ses plots gardent la charge par defaut, sans contrainte.")
            continue
        L.append(f"# port {p} : " + ", ".join(f"{cs} {nom}" for cs, _, nom in b["mems"]))
        h = f"sclk_{p}"
        L += [
            f"create_generated_clock -name {h} -source [get_pins p_clk/p2c] -edges {{2 4 6}} [get_ports {X}_SCLK]",
            f"lappend xspi_horloges {h}",
            f"set_load {b['C_sclk']:.2f} [get_ports {X}_SCLK]",
            f"set_load {b['C_dq']:.2f} [ports {{{X}_DQ? {X}_DQS}}]",
        ]
        for cs, cap in sorted(b["C_cs"].items()):
            L.append(f"set_load {cap:.2f} [get_ports {X}_{cs}_N]")
        L += [
            f"set dq_{p} [ports {{{X}_DQ? {X}_DQS}}]",
            f"set cs_{p} [ports {{{X}_CS?_N}}]",
        ]
        for nom, vmax, vmin in ((f"$dq_{p}", b["dq_max"], b["dq_min"]),
                                (f"$cs_{p}", b["cs_max"], b["cs_min"])):
            L += [
                f"set_output_delay -clock {h} -max {vmax:.3f} {nom}",
                f"set_output_delay -clock {h} -min {vmin:.3f} {nom}",
                f"set_output_delay -clock {h} -clock_fall -max {vmax:.3f} -add_delay {nom}",
                f"set_output_delay -clock {h} -clock_fall -min {vmin:.3f} -add_delay {nom}",
            ]
        L += [
            f"set_input_delay -clock {h} -max {b['in_max']:.3f} $dq_{p}",
            f"set_input_delay -clock {h} -min {b['in_min']:.3f} $dq_{p}",
            f"set_input_delay -clock {h} -clock_fall -max {b['in_max']:.3f} -add_delay $dq_{p}",
            f"set_input_delay -clock {h} -clock_fall -min {b['in_min']:.3f} -add_delay $dq_{p}",
            f"group_path -name xspi_{p}_sorties -to [concat $dq_{p} $cs_{p}]",
            f"group_path -name xspi_{p}_entrees_desc -from $dq_{p} -fall_to [get_clocks clk]",
            f"group_path -name xspi_{p}_entrees_mont -from $dq_{p} -rise_to [get_clocks clk]",
        ]
    L += [
        "if { [llength $xspi_horloges] > 0 } {",
        "   set_clock_uncertainty -setup 0.5 [get_clocks $xspi_horloges]",
        "   set_clock_uncertainty -hold  0.1 [get_clocks $xspi_horloges]",
        "   set_clock_groups -asynchronous -group [get_clocks $xspi_horloges] -group [get_clocks tck]",
        "}",
        "",
    ]
    return "\n".join(L)


def cmd_sdc(a):
    d = charger(a.memoires)
    src = os.path.join(PUCE, "tahx_puce.sdc")
    t = open(src).read()
    i, j = t.find(DEBUT_XSPI), t.find(FIN_XSPI)
    if i < 0 or j < i:
        sys.exit(f"{src} : blocs '{DEBUT_XSPI}' / '{FIN_XSPI}' introuvables")
    entete = ("# tahx_puce_xspi.sdc : tahx_puce.sdc avec le budget d'E/S xSPI (budget_xspi.py sdc).\n"
              "# Ne pas modifier a la main : changer memoires.json et regenerer.\n")
    texte = entete + t[:i] + bloc_sdc(d, a.memoires) + "\n" + t[j:]
    sortie = os.path.join(PUCE, "tahx_puce_xspi.sdc")
    open(sortie, "w").write(texte)
    print(f"ecrit {os.path.relpath(sortie)}")
    for p in sorted(d["ports"]):
        b = budget_port(d, p)
        if b:
            print(f"  port {p} : DQ sortie -max {b['dq_max']:.2f} -min {b['dq_min']:.2f} ; "
                  f"CS# -max {b['cs_max']:.2f} -min {b['cs_min']:.2f} ; "
                  f"entree -max {b['in_max']:.2f} -min {b['in_min']:.2f} ns ; "
                  f"charges SCLK {b['C_sclk']:.1f}, DQ {b['C_dq']:.1f} pF")
            if b["C_dq"] > CAP_MAX_16MA:
                print(f"  ATTENTION port {p} : {b['C_dq']:.1f} pF sur DQ, au-dela des "
                      f"{CAP_MAX_16MA} pF caracterises du plot 16 mA")


# ------------------------------------------------------------------------------ pente
def table_plot(lib, cellule, broche, sorte):
    t = open(lib).read()
    i = t.index(f"cell ({cellule})")
    j = t.index(f"pin ({broche})", i)
    k = t.index(f"{sorte} (", j)
    corps = t[k:t.index("}", k)]
    idx1 = [float(x) for x in re.search(r'index_1 \("([^"]*)"\)', corps).group(1).split(",")] \
        if "index_1" in corps else None
    idx2 = [float(x) for x in re.search(r'index_2 \("([^"]*)"\)', corps).group(1).split(",")] \
        if "index_2" in corps else None
    if idx1 is None or idx2 is None:              # gabarit de la bibliotheque
        g = re.search(r"%s \((\w+)\)" % sorte, corps).group(1)
        gt = t[t.index(f"lu_table_template ({g})"):]
        gt = gt[:gt.index("}")]
        idx1 = [float(x) for x in re.search(r'index_1 \("([^"]*)"\)', gt).group(1).split(",")]
        idx2 = [float(x) for x in re.search(r'index_2 \("([^"]*)"\)', gt).group(1).split(",")]
    vals = [[float(x) for x in r.split(",")] for r in re.findall(r'"([^"]*)"', corps.split("values")[1])]
    vdd = float(re.search(r"voltage_map \(iovdd, ([\d.]+)\)", t).group(1))
    return idx1, idx2, vals, vdd


def interp(xs, ys, x):
    if x <= xs[0]:
        k = 0
    elif x >= xs[-1]:
        k = len(xs) - 2
    else:
        k = max(i for i in range(len(xs) - 1) if xs[i] <= x)
    return ys[k] + (ys[k + 1] - ys[k]) * (x - xs[k]) / (xs[k + 1] - xs[k])


def cmd_pente(a):
    d = charger(a.memoires)
    pdk = a.pdk or os.environ.get("PDK_ROOT")
    if not pdk:
        sys.exit("--pdk ou PDK_ROOT")
    rep = os.path.join(pdk, "ihp-sg13cmos5l", "libs.ref", "sg13cmos5l_io", "lib")
    libs = [("lent", "sg13cmos5l_io_slow_1p08V_3p0V_125C.lib"),
            ("typique", "sg13cmos5l_io_typ_1p2V_3p3V_25C.lib")]
    c = d["carte"]
    print(f"carte : tampon sur SCLK {'oui' if c['tampon_sclk'] else 'non'}")
    for p in sorted(d["ports"]):
        b = budget_port(d, p)
        if not b:
            continue
        C_direct = sum(m["C_horloge"] for _, m, _ in b["mems"]) + c["C_piste"]
        print(f"port {p} : SCLK sans tampon {C_direct:.1f} pF ; charge au plot {b['C_sclk']:.1f} pF ; "
              f"DQ {b['C_dq']:.1f} pF ; exigence de pente {b['pente'] or 'aucune'} V/ns")
        for coin, f in libs:
            for C, quoi in ((C_direct, "SCLK sans tampon"), (b["C_dq"], "DQ")):
                pires = []
                for sorte in ("rise_transition", "fall_transition"):
                    i1, i2, v, vdd = table_plot(os.path.join(rep, f), "sg13cmos5l_IOPadOut16mA", "pad", sorte)
                    ligne = [interp(i1, [r[k] for r in v], 0.33) for k in range(len(i2))]
                    pires.append(interp(i2, ligne, C))
                tr = max(pires)
                pente = 0.8 * vdd / tr
                verdict = ""
                if quoi.startswith("SCLK") and b["pente"]:
                    verdict = "  OK" if pente >= b["pente"] else "  INSUFFISANTE : tampon sur la carte"
                hors = "  (au-dela de la caracterisation)" if C > CAP_MAX_16MA else ""
                print(f"   {coin:8s} {quoi:17s} {C:5.1f} pF : 10-90 % {tr:5.2f} ns, "
                      f"{pente:4.2f} V/ns{verdict}{hors}")


# ----------------------------------------------------------------------------- marges
def chemins(rpt):
    """[(groupe, type max / min, debut, fin, marge)] d'un rapport report_checks (format full)."""
    out, cur = [], {}
    for l in open(rpt, errors="replace"):
        s = l.strip()
        if s.startswith("Startpoint:"):
            cur = {"debut": s.split()[1]}
        elif s.startswith("Endpoint:"):
            cur["fin"] = s.split()[1]
        elif s.startswith("Path Group:"):
            cur["groupe"] = s.split(":", 1)[1].strip()
        elif s.startswith("Path Type:"):
            cur["type"] = s.split(":", 1)[1].strip()
        elif "slack" in s and cur.get("groupe"):
            m = re.match(r"(-?\d+(?:\.\d+)?)\s+slack", s)
            if m:
                out.append((cur["groupe"], cur.get("type"), cur.get("debut"), cur.get("fin"),
                            float(m.group(1))))
                cur = {}
    return out


def cmd_marges(a):
    coins = {}
    for racine, _, fichiers in os.walk(a.etape):
        for f in fichiers:
            if not f.endswith(".rpt"):
                continue
            coin = os.path.basename(racine)
            for g, typ, deb, fin, m in chemins(os.path.join(racine, f)):
                if not g.startswith("xspi_") or typ not in ("max", "min"):
                    continue
                cle = (coin, g, "setup" if typ == "max" else "hold")
                if cle not in coins or m < coins[cle][0]:
                    coins[cle] = (m, deb, fin)
    if not coins:
        sys.exit(f"aucun chemin des groupes xspi_* sous {a.etape} : la STA a-t-elle lu "
                 "tahx_puce_xspi.sdc (SIGNOFF_SDC_FILE) ?")
    T = a.periode
    for coin in sorted({k[0] for k in coins}):
        print(f"== {coin}")
        for p in ("A", "B"):
            def m(g, s):
                v = coins.get((coin, f"xspi_{p}_{g}", s))
                return v[0] if v else None
            so_s, so_h = m("sorties", "setup"), m("sorties", "hold")
            if so_s is None and so_h is None:
                continue
            fd_s, fd_h = m("entrees_desc", "setup"), m("entrees_desc", "hold")
            mo_s, mo_h = m("entrees_mont", "setup"), m("entrees_mont", "hold")
            f = lambda x: "   -  " if x is None else f"{x:+6.2f}"
            print(f"  port {p}  sorties vues par la memoire : etablissement {f(so_s)}, maintien {f(so_h)}")
            ech = {0: (mo_s, mo_h), 1: (fd_s, fd_h),
                   2: (None if mo_s is None else mo_s + T, None if mo_h is None else mo_h - T)}
            sures = []
            for k in (0, 1, 2):
                s_, h_ = ech[k]
                ok = s_ is not None and h_ is not None and s_ >= 0 and h_ >= 0
                if ok:
                    sures.append(str(k))
                print(f"          entrees SAMPLE = {k} : etablissement {f(s_)}, maintien {f(h_)}"
                      f"{'  sure' if ok else ''}")
            print(f"          SAMPLE sures : {', '.join(sures) if sures else 'aucune'}")
    print("Pires chemins (debut -> fin) :")
    for (coin, g, s), (mv, deb, fin) in sorted(coins.items(), key=lambda kv: kv[1][0])[:8]:
        print(f"  {mv:+7.2f}  {coin} {g} {s} : {deb} -> {fin}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commun = argparse.ArgumentParser(add_help=False)
    commun.add_argument("--memoires", default=os.path.join(ICI, "memoires.json"))
    sp = ap.add_subparsers(dest="cmd", required=True)
    sp.add_parser("sdc", parents=[commun])
    q = sp.add_parser("pente", parents=[commun])
    q.add_argument("--pdk")
    r = sp.add_parser("marges", parents=[commun])
    r.add_argument("etape")
    r.add_argument("--periode", type=float, default=31.25)
    a = ap.parse_args()
    {"sdc": cmd_sdc, "pente": cmd_pente, "marges": cmd_marges}[a.cmd](a)


if __name__ == "__main__":
    main()
