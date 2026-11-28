# Formes d'un GDS autour d'un point, couche par couche, avec la cellule d'origine.
#
#   klayout -b -r zoom_gds.py -rd gds=puce.gds -rd x=5436.85 -rd y=1981.48 \
#           [-rd r=6] [-rd couches=126/0,126/22,125/0] [-rd top=tahx_puce]
#
# Pour une violation DRC : quelles formes (dessin, remplissage, via) se font face, et
# de quelle cellule elles viennent (sommet, macro, cellule de remplissage, plot).
# pylint: disable=undefined-variable,import-error
import sys
import pya

try:
    gds, x, y
except NameError:
    print("usage : klayout -b -r zoom_gds.py -rd gds=F -rd x=X -rd y=Y [-rd r=6] [-rd couches=126/0,126/22]")
    sys.exit(1)
r = float(globals().get("r", 6))
couches = globals().get("couches", "126/0,126/22,125/0,50/0,50/22")
ly = pya.Layout()
ly.read(gds)
top = ly.cell(globals()["top"]) if "top" in globals() else ly.top_cell()
x, y = float(x), float(y)
fen = pya.DBox(x - r, y - r, x + r, y + r)
print(f"{gds} : cellule {top.name}, fenetre {fen}")
for c in couches.split(","):
    l, d = map(int, c.split("/"))
    li = ly.find_layer(l, d)
    if li is None:
        print(f"\n{c} : couche absente")
        continue
    it = top.begin_shapes_rec_touching(li, fen)
    lignes = []
    while not it.at_end():
        b = it.shape().dbbox().transformed(it.dtrans())
        lignes.append(f"   {b.left:10.3f} {b.bottom:10.3f} {b.right:10.3f} {b.top:10.3f}"
                      f"  ({b.width():.3f} x {b.height():.3f})  {it.cell().name}")
        it.next()
    print(f"\n{c} : {len(lignes)} forme(s)")
    for t in sorted(lignes)[:60]:
        print(t)
    if len(lignes) > 60:
        print(f"   ... {len(lignes) - 60} de plus")
