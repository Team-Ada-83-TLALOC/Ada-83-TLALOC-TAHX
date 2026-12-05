#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
# SPDX-License-Identifier: GPL-3.0-or-later
#
# RTL du sommet TAHX_SOC pour la puce : toute la logique hors macros (liaison de
# TAHX_1, attributs, matrice, ports xSPI, peripheriques, debogage) a plat, les huit
# macros en boites noires (instances u_noyau.u_tahx_1.u_core.u_stack, ...).
#
# Usage : pnr_InO/puce/extraire_soc.sh [--brut brut.il]
#   sans --brut : analyse GHDL de vhdl_InO (Z_analyze.sh 08) puis de vhdl_SoC (ordre
#   des sources du banc S13_TAHX_SOC), elaboration de TAHX_SOC par GHDL-Yosys.
# Ecrit :
#   src/tahx_soc_sommet.v   module TAHX_SOC (cellules generiques Yosys, comme
#                           assemblage/src/tahx_1_sommet.v)
#   src/extraire.log        journal Yosys
# et verifie que les ports des macros (nom, sens, largeur) sont ceux des boites noires
# de l'assemblage (assemblage/src/bb/*.v) et des netlists des vues routees
# (macros/<m>/vues/<m>.nl.v) : les macros ne changent pas, la puce reprend leurs vues.
# (Comparaison des ports, pas du texte : l'ordre d'ecriture varie selon l'installation
# de Yosys / GHDL.) Outils : les memes que pour les macros (Yosys 0.33 et son greffon
# ghdl, champs d'enregistrement en x.champ) ; un Yosys plus recent (nix-shell de
# LibreLane) ecrit x[champ] et la netlist ne se relierait plus aux macros : erreur.
#
# Variables : GHDL_PREFIX (ex. /usr/lib/ghdl/mcode/vhdl) si le greffon ghdl de Yosys
# ne trouve pas seul les bibliotheques VHDL de GHDL.
set -euo pipefail
ICI=$(cd "$(dirname "$0")" && pwd)
RACINE=$(cd "$ICI/../.." && pwd)
BB=$RACINE/pnr_InO/assemblage/src/bb
M="stack_unit_16_8 ino_decode_queue ino_decode_predict ino_exec_entier ino_exec_arith ino_system ino_data_cache ino_fetch"
# ordre d'analyse de vhdl_SoC : celui des sources du banc S13_TAHX_SOC
SOC="S0_SOC_TYPES S1_SOC_MATRICE S3_XSPI_PHY S2_XSPI_CONTROLLER S4_XSPI_PORT S5_UART
     S6_I2C_BITS S7_I2C S8_JTAG_TAP S9_DEBUG_MODULE S10_SOC_REGISTRES S11_TEMPORISATEUR
     S12_SYSTEME S13_TAHX_SOC S14a_SOC_BSR_TABLE S14_SOC_BSR S15_TAHX_SOC"

BRUT=""
if [ "${1:-}" = "--brut" ]; then BRUT=$2; fi
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$ICI/src"

if [ -z "$BRUT" ]; then
   echo "== Analyse GHDL (vhdl_InO, puis vhdl_SoC)"
   ( cd "$RACINE/vhdl_InO" && ./Z_analyze.sh 08 > "$TMP/analyse.log" 2>&1 ) \
      || { echo "echec de Z_analyze.sh :"; tail -20 "$TMP/analyse.log"; exit 1; }
   for f in $SOC; do
      ( cd "$RACINE/vhdl_InO" && ghdl -a --std=08 "../vhdl_SoC/$f.vhd" ) \
         || { echo "echec de l'analyse de vhdl_SoC/$f.vhd"; exit 1; }
   done
   PREFIX_OPT=""
   [ -n "${GHDL_PREFIX:-}" ] && PREFIX_OPT="--PREFIX=$GHDL_PREFIX"
   echo "== Elaboration de TAHX_SOC"
   ( cd "$RACINE/vhdl_InO" && yosys -m ghdl -q -p "
        ghdl $PREFIX_OPT --std=08 TAHX_SOC
        hierarchy -check -top TAHX_SOC
        write_rtlil $TMP/brut.il" > "$TMP/elab.log" 2>&1 ) \
      || { echo "echec de l'elaboration :"; tail -20 "$TMP/elab.log"; exit 1; }
   BRUT=$TMP/brut.il
fi

echo "== Extraction du sommet (macros en boites noires) : $(yosys -V)"
yosys -q -l "$ICI/src/extraire.log" -p "
read_rtlil $BRUT
hierarchy -check -top TAHX_SOC
blackbox $M
hierarchy -top TAHX_SOC
chformal -remove
proc
flatten
opt_clean
tee -q -o $TMP/sommet.stat stat
write_verilog -noattr $ICI/src/tahx_soc_sommet.v
write_verilog -noattr -blackboxes $TMP/macros_bb.v
"
sed -i '1i // TAHX_SOC hors macros (8 boites noires), ecrit par pnr_InO/puce/extraire_soc.sh' \
   "$ICI/src/tahx_soc_sommet.v"

python3 - "$TMP/macros_bb.v" "$BB" "$RACINE/pnr_InO/macros" <<'PY'
# Comparaison des PORTS (nom, sens, largeur), pas du texte : l'ordre d'ecriture de
# Yosys / GHDL varie d'une installation a l'autre. References : les boites noires de
# l'assemblage (assemblage/src/bb) et la netlist des vues routees (vues/<m>.nl.v).
import re, sys, os
DECL = re.compile(r"^\s*(input|output|inout)\s*(?:\[(\d+):(\d+)\])?\s*(\\\S+|[^\s;]+)\s*;", re.M)

def ports(texte):
    return {n.lstrip("\\"): (d, abs(int(a) - int(b)) + 1 if a else 1)
            for d, a, b, n in DECL.findall(texte)}

def ecarts(nouveau, ref):
    e = [f"{n} absent" for n in sorted(set(nouveau) - set(ref))]
    e += [f"{n} en trop" for n in sorted(set(ref) - set(nouveau))]
    e += [f"{n} {ref[n]} -> {nouveau[n]}" for n in sorted(set(nouveau) & set(ref)) if nouveau[n] != ref[n]]
    return e

s = open(sys.argv[1]).read()
erreurs = []
crochets = re.search(r"^\s*(?:input|output|inout)\b.*\\\S+\[[A-Za-z_]\w*\]", s, re.M) is not None
for m in re.finditer(r"(?:\(\*[^)]*\*\)\s*)*module (\S+)\(.*?endmodule\n", s, re.S):
    nom, p = m.group(1), ports(m.group(0))
    refs = {"assemblage/src/bb": os.path.join(sys.argv[2], nom + ".v"),
            "vues/" + nom + ".nl.v": os.path.join(sys.argv[3], nom, "vues", nom + ".nl.v")}
    etats = []
    for etiquette, f in refs.items():
        if not os.path.isfile(f):
            etats.append(f"{etiquette} absent")
            continue
        texte = open(f).read()
        if f.endswith(".nl.v"):
            k = texte.find("module " + nom)
            texte = texte[k:texte.find("endmodule", k)]
        e = ecarts(p, ports(texte))
        etats.append(f"{etiquette} {'identiques' if not e else 'DIFFERENTS'}")
        if e:
            erreurs.append(nom)
            for x in e[:8]:
                print(f"      {nom} / {etiquette} : {x}")
            if len(e) > 8:
                print(f"      ... {len(e) - 8} autres ecarts")
    print(f"   {nom:20s} {len(p):4d} ports ; " + ", ".join(etats))
if erreurs:
    print("ERREUR : ports de macro changes (" + ", ".join(sorted(set(erreurs))) + ")")
    if crochets:
        print("   Champs d'enregistrement nommes x[champ] au lieu de x.champ : Yosys ou greffon\n"
              "   GHDL different de celui des macros (Yosys 0.33, greffon ghdl : x.champ).\n"
              "   La netlist du sommet ne se relierait pas aux macros. Lancer l'extraction\n"
              "   avec les memes outils que les macros (hors nix-shell chez Vincent).")
    sys.exit(1)
PY
c=$(grep -m1 'Number of cells' "$TMP/sommet.stat" | awk '{print $NF}')
echo "src/tahx_soc_sommet.v : $c cellules RTL hors macros"
