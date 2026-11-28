#!/usr/bin/env bash
# DRC KLayout de la puce hors LibreLane, avec le jeu de regles d'IHP (run_drc.py).
#
#   ./drc_puce.sh GDS|runs/RUN_x [--mp N] [--complet] [--antennes] [--sortie DOSSIER] [--top CELLULE]
#                     [--table T ...]   (seulement ces tables du jeu, par ex. --table nwell)
#
# Par defaut : regles minimales (--minimum_drc, celles du controle d'IHP), sans la
# densite (deja verifiee par le flux, KLayout.Density), le jeu decoupe en N parties en
# parallele (--mp, 4 par defaut).
#
# Pourquoi une copie du jeu de regles : dans ihp-sg13cmos5l.drc, la mise en place de la
# connectivite de toute la puce (« DRC connectivity setup », un seul coeur, plus de
# 18 h sur la puce le 23 novembre) se fait des que le FEOL est verifie, alors que ses
# seuls usages (NW.b, NW.b1, regles de NWell par net) sont sautes en DRC minimal. La
# copie ne change que cette condition :
#   CONNECTIVITY_RULES = !bool_check?($precheck_drc) && (FEOL || ...)
# En DRC minimal, le jeu « maximal » (regles en plus) est aussi saute (--disable_extra_rules).
# --complet : toutes les regles (connectivite comprise, tres long), jeu non modifie.
# --antennes : regles d'antenne seules (--antenna_only), a part.
#
# Resultat : DOSSIER/<mode>/*_full.lyrdb, resume par ../outils/resume_lyrdb.py.
set -euo pipefail

usage() { sed -n '2,20p' "$0"; exit 1; }
[ $# -ge 1 ] || usage
# un dossier de run (runs/RUN_x) : son GDS final, rempli
if [ -d "$1" ]; then
    set -- "$(ls "$1"/final/gds/*.gds 2>/dev/null | head -1)" "${@:2}"
    [ -n "$1" ] || { echo "pas de final/gds/*.gds dans ce run"; exit 1; }
fi
GDS=$(realpath "$1"); shift
MP=4; MODE=min; SORTIE=""; TOP=tahx_puce; TABLES=()
while [ $# -gt 0 ]; do
    case "$1" in
        --mp) MP=$2; shift 2 ;;
        --complet) MODE=complet; shift ;;
        --antennes) MODE=antennes; shift ;;
        --sortie) SORTIE=$2; shift 2 ;;
        --top) TOP=$2; shift 2 ;;
        --table) TABLES+=("--table=$2"); shift 2 ;;
        *) usage ;;
    esac
done
[ -f "$GDS" ] || { echo "GDS introuvable : $GDS"; exit 1; }
: "${PDK_ROOT:?PDK_ROOT non defini (shell nix de LibreLane)}"
PDK=${PDK:-ihp-sg13cmos5l}
SRC=$PDK_ROOT/$PDK/libs.tech/klayout/tech/drc
[ -f "$SRC/run_drc.py" ] || { echo "run_drc.py introuvable dans $SRC"; exit 1; }
ICI=$(cd "$(dirname "$0")" && pwd)
SORTIE=${SORTIE:-$ICI/drc/$(date +%Y%m%d_%H%M)}
mkdir -p "$SORTIE"
# -L : le jeu de sg13cmos5l contient des liens symboliques relatifs (rule_decks/...),
# qui ne pointeraient plus nulle part dans la copie
# (seulement le jeu lui-meme : testing/ et docs/ ont des liens morts dans certains PDK)
rm -rf "$SORTIE/jeu"; mkdir -p "$SORTIE/jeu"
cp -L "$SRC"/*.drc "$SRC"/*.py "$SORTIE/jeu/"
cp -rL "$SRC/rule_decks" "$SORTIE/jeu/"
[ -f "$SORTIE/jeu/rule_decks/layers_def.drc" ] || { echo "copie du jeu incomplete (rule_decks/layers_def.drc absent)"; exit 1; }
DECK=$SORTIE/jeu/ihp-sg13cmos5l.drc
AIDE=$(python3 "$SORTIE/jeu/run_drc.py" --help 2>&1) || { echo "run_drc.py --help a echoue :"; echo "$AIDE" | tail -5; exit 1; }
a_option() { grep -q -- "$1" <<<"$AIDE"; }

OPTS=(--path="$GDS" --topcell="$TOP" --run_dir="$SORTIE/$MODE" "${TABLES[@]}")
a_option "--mp" && OPTS+=(--mp="$MP") || echo "(run_drc.py sans --mp : un seul processus)"
case $MODE in
    min)
        # --minimum_drc dans les PDK recents ; --precheck_drc avant (meme variable
        # PRECHECK_DRC dans le jeu)
        if a_option "--minimum_drc"; then MINI=--minimum_drc
        elif a_option "--precheck_drc"; then MINI=--precheck_drc
        else echo "run_drc.py sans --minimum_drc ni --precheck_drc : essayer --complet"; exit 1; fi
        if ! grep -q 'precheck_drc' "$DECK"; then
            echo "ATTENTION : precheck_drc absent de $(basename "$DECK"), jeu non modifie"
        elif grep -q '^CONNECTIVITY_RULES = FEOL ||' "$DECK"; then
            # $precheck_drc (le -rd) et non PRECHECK_DRC : selon la version du jeu, cette
            # constante est definie apres CONNECTIVITY_RULES (NameError, 26 novembre)
            # toute la condition : la partie « nwell » de --mp demande aussi la connectivite
            # (TABLES.any? conn_tables), 12 h sans fin le 26 novembre
            sed -i 's/^CONNECTIVITY_RULES = FEOL || \(.*\)$/CONNECTIVITY_RULES = !bool_check?($precheck_drc) \&\& (FEOL || \1)/' "$DECK"
            echo "jeu copie : connectivite sautee en DRC minimal ($(grep -n '^CONNECTIVITY_RULES' "$DECK"))"
        else
            echo "ATTENTION : ligne CONNECTIVITY_RULES non reconnue, jeu non modifie (connectivite comprise, long) :"
            grep -n 'CONNECTIVITY_RULES *=' "$DECK" || true
        fi
        # le jeu « maximal » (regles en plus) n'est pas du controle minimal ; les PDK
        # recents l'excluent d'office avec --minimum_drc
        OPTS+=("$MINI" --no_density --disable_extra_rules) ;;
    complet) OPTS+=(--no_density) ;;
    antennes) OPTS+=(--antenna_only) ;;
esac

echo "GDS $GDS ($(date -r "$GDS" '+%d/%m %H:%M'), $(du -h "$GDS" | cut -f1)), cellule $TOP, mode $MODE -> $SORTIE/$MODE"
case "$GDS" in
    */final/gds/*) ;;
    *) echo "ATTENTION : ce GDS n'est pas le final/gds d'un run (sans remplissage ni retouches ?)" ;;
esac
echo "python3 $SORTIE/jeu/run_drc.py ${OPTS[*]}"
# run_drc.py sort en erreur des qu'il trouve une violation : le resume se fait quand meme
python3 "$SORTIE/jeu/run_drc.py" "${OPTS[@]}" 2>&1 | tee "$SORTIE/$MODE.log" || echo "(run_drc.py : code de sortie non nul)"
R=$(ls "$SORTIE/$MODE"/*_full.lyrdb 2>/dev/null || ls "$SORTIE/$MODE"/*.lyrdb)
python3 "$ICI/../outils/resume_lyrdb.py" $R | tee "$SORTIE/$MODE.resume.txt"
