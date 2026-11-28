# Remplissage de la puce TAHX (KLAYOUT_FILLER_SCRIPT de LibreLane, flux Chip).
#
# D'apres libs.tech/klayout/tech/scripts/filler.py du PDK ouvert d'IHP (Apache 2.0,
# IHP PDK Authors) : Activ et GatPoly par remplissage_activ.lym (regles et motifs du
# PDK, zones interdites en mode hierarchique : la macro du PDK depasse 56 Go sur la
# puce ; -rd activ_pdk pour elle) ; metal par remplissage_metal.lym (meme dossier, ou
# -rd metal_lym=chemin), plus dense en Metal2 a Metal4 (voir l'en-tete de la macro).
#
#   klayout -b -zz -r remplir.py -rd output_file=sortie.gds [-rd metal_lym=...]
#           [-rd ecart_metal=0.42] [-rd origine=auto|fixe|multi] [-rd barres=8,4]
#           [-rd sans_passe2] [-rd activ_pdk] [-rd activ_lym=...]
#           [-rd no_activ] [-rd no_metal] entree.gds
#
# LibreLane passe output_file, PDK_ROOT et PDK. Les reglages (ecart_metal, origine,
# barres, sans_passe2) viennent de reglages.json a cote de ce script (ecrit par
# generer_puce.py --remplissage dense : toutes les versions de LibreLane n'ont pas
# KLAYOUT_FILLER_DEFINES), puis des -rd, qui l'emportent ; ils sont transmis a la
# macro en variables globales Ruby.
# pylint: disable=import-error,undefined-variable

import json
import os
import pathlib
import resource
import sys
import time
import pya

# Sortie ligne a ligne : sans cela, LibreLane (tube) ne recoit rien avant la fin, et un
# arret brutal (plafond de memoire) laisse un journal vide.
try:
    sys.stdout.reconfigure(line_buffering=True)
except AttributeError:
    pass
T0 = time.time()


def etape(texte):
    # pic de memoire du processus (Linux : ru_maxrss en Ko)
    pic = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024 / 1024
    print(f"[remplir {time.time() - T0:7.0f} s, pic {pic:5.1f} Go] {texte}", flush=True)


try:
    output_file
except NameError:
    print("output_file manquant : -rd output_file=<sortie.gds>")
    sys.exit(1)

try:
    ICI = pathlib.Path(__file__).resolve().parent
except NameError:
    ICI = None

try:
    metal_lym
except NameError:
    if ICI is None:
        print("metal_lym manquant : -rd metal_lym=<chemin de remplissage_metal.lym>")
        sys.exit(1)
    metal_lym = str(ICI / "remplissage_metal.lym")

reglages = {"ecart_metal": "0.42", "origine": "multi", "barres": "12,8,4"}
if ICI is not None and (ICI / "reglages.json").is_file():
    reglages.update({k: (",".join(f"{x:g}" for x in v) if isinstance(v, list) else str(v))
                     for k, v in json.load(open(ICI / "reglages.json")).items()})
for k in ("ecart_metal", "origine", "barres", "sans_passe2", "coeur"):
    if k in globals():
        reglages[k] = str(globals()[k])
etape("Reglages du remplissage : " + ", ".join(f"{k}={v}" for k, v in sorted(reglages.items())))
ruby = pya.Macro()
ruby.interpreter = pya.Macro.Ruby
ruby.text = "\n".join([f'$ecart_metal = "{float(reglages["ecart_metal"]):g}"',
                        f'$origine = "{reglages["origine"]}"',
                        '$barres = "' + ",".join(f"{float(x):g}" for x in str(reglages["barres"]).split(",")) + '"']
                       + ([f'$coeur = "{reglages["coeur"]}"'] if reglages.get("coeur") else [])
                       + (["$sans_passe2 = true"]
                          if str(reglages.get("sans_passe2", "false")).lower() not in ("false", "0", "")
                          else []))
ruby.run()

if not os.path.isfile(metal_lym):
    print(f"macro de remplissage introuvable : {metal_lym}")
    sys.exit(1)

if 'no_activ' in globals():
    etape("Remplissage Activ / GatPoly saute (no_activ)")
else:
    if 'activ_pdk' in globals():
        act = pathlib.Path(os.environ['PDK_ROOT']) / os.environ['PDK'] / \
            "libs.tech/klayout/tech/macros/sg13cmos5l_filler_ActGatP.lym"
    else:
        try:
            activ_lym
        except NameError:
            activ_lym = str(pathlib.Path(metal_lym).with_name("remplissage_activ.lym"))
        act = pathlib.Path(activ_lym)
    etape(f"Start filling ActGatP ({act})")
    pya.Macro(str(act)).run()
    etape("ActGatP fini")

if 'no_metal' in globals():
    etape("Remplissage metal saute (no_metal)")
else:
    etape(f"Start filling Metal ({metal_lym})")
    pya.Macro(metal_lym).run()
    etape("Metal fini")

layout = pya.CellView.active().layout()
layout.write(output_file)
etape(f"ecrit : {output_file}")
