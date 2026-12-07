# pnr_InO/puce — la puce TAHX : TAHX_SOC dans sa couronne de plots

Suite de l'assemblage (`pnr_InO/assemblage`, 8 macros, clos à 27,5 ns) : le sommet
devient `tahx_puce`, les 64 plots d'IHP autour de `TAHX_SOC` (cœur, attributs, matrice,
deux ports xSPI, UART, I2C, temporisateur, registres système, TAP JTAG et débogage),
avec le flux **Chip** de LibreLane 3 (couronne de plots, anneau de garde, remplissage,
densité). Les macros ne changent pas : mêmes vues, GDS et `.lib` que l'assemblage.

```
pnr_InO/puce/extraire_soc.sh        # src/tahx_soc_sommet.v (GHDL + Yosys, ~5 s)
pnr_InO/puce/plots.py               # src/tahx_puce.v (plots), brochage
pnr_InO/puce/generer_puce.py        # config_puce_v11h.yaml (31,25 ns ; PASSATION_SOC_TAHX.md § 5.18)
cd pnr_InO/puce
python3 -m librelane config_puce_v11h.yaml   # depuis CE dossier : greffon librelane_plugin_tahx
```

La configuration insère l'étape `TAHX.ReparerHorloge` après `OpenROAD.CTS` (fils
d'horloge recoupés après la légalisation, § 5.18 de la passation). Elle vient du greffon
`librelane_plugin_tahx/`, que LibreLane cherche dans `sys.path` : lancer LibreLane depuis
`pnr_InO/puce` (`python3 -m librelane --version` doit afficher le greffon), ou
`generer_puce.py --sans-horloge`.

## Fichiers

| fichier | rôle |
|---|---|
| `extraire_soc.sh` | analyse GHDL de `vhdl_InO` puis de `vhdl_SoC`, élaboration de `TAHX_SOC`, extraction du sommet (tout hors macros, à plat, cellules génériques Yosys) ; vérifie que les boîtes noires des macros sont celles de `assemblage/src/bb` (ports inchangés) |
| `plots.py` | **seule source du brochage** (`COTES`, `SIG`) ; écrit `src/tahx_puce.v` ; `--md` affiche le tableau |
| `generer_puce.py` | configuration LibreLane (flux Chip) ; reprend de `assemblage/generer_config.py` les positions des macros, les LEF à OBS peigne, les GDS et les `.lib` |
| `tahx_puce.sdc` | SDC de la puce (horloges `clk`, `tck`, E/S) |
| `ip/bondpad_70x70/` | plot de soudure 70 × 70 µm à 5 couches, du gabarit de puce d'IHP (`PROVENANCE.txt`) |
| `librelane_plugin_tahx/` | greffon LibreLane : étape `TAHX.ReparerHorloge` (`repair_clock_nets` puis légalisation, après la CTS) |
| `remplissage/` | remplissage dense (`KLAYOUT_FILLER_SCRIPT`), d'après celui du PDK (Apache-2.0) ; voir ci-dessous |

## Géométrie

- **Cœur** (`CORE_AREA`) = la puce de l'assemblage v11h, 7 079,52 × 4 238,64 µm, macros
  aux mêmes positions relatives, décalé de (380,16 ; 380,10) : x au pas de 0,48, y au pas
  de 0,42, les macros restent sur les pistes.
- **Puce** (`DIE_AREA`) : 7 840 × 4 999 µm (7,84 × 5,00 mm). Anneau de 380 µm : 140 µm
  de bord (`PAD_EDGE_SPACING` du PDK, anneau de garde ; les plots de soudure y
  débordent de 70 µm), plots de 180 µm, anneau d'alimentation du cœur (2 × (15 + 5) µm)
  et ≈ 20 µm. `generer_puce.py` arrondit la puce au micron et l'ajuste pour que
  `pad_cfg.tcl` de LibreLane tombe juste (reste de chaque bout de côté multiple du site
  de 1 µm).
- **Logique du SoC** : ≈ 21 800 cellules (Yosys + ABC, coin lent : 0,33 mm², dont
  0,165 mm² pour les deux contrôleurs xSPI), placée librement par le placement global
  (place libre : ≈ 15 mm² hors macros). Les régions sud-ouest / sud-est d'ARCHI § 8
  viendront si le placement les demande.

## Brochage (proposition, `plots.py`)

16 plots par côté, comme les contacts d'un côté du QFN64 ; LibreLane les répartit à
pas constant. Ordre : de gauche à droite au sud et au nord, de bas en haut à l'est et à
l'ouest.

| côté | plots |
|---|---|
| ouest | MEM_RESET_A# CS1# CS0# DQ0-3 IOVSS IOVDD SCLK DQS DQ4-7 VDD (xSPI A) |
| sud | VSS DQ7-4 DQS SCLK IOVDD IOVSS DQ3-0 CS0# CS1# MEM_RESET_B# (xSPI B) |
| est | UART_TX UART_RX SCL SDA VDD VSS GPIO4 GPIO5 IOVDD IOVSS GPIO6 GPIO7 TCK TMS TDI TDO |
| nord | VDD VSS GPIO0 GPIO1 IOVDD IOVSS VDD VSS CLK RESET IOVDD IOVSS GPIO2 GPIO3 VDD VSS |

44 signaux, 5 VDD, 5 VSS, 5 IOVDD, 5 IOVSS, réserve 0. Cellules : xSPI en 16 mA
(`IOPadInOut16mA` pour DQ et DQS, `IOPadTriOut16mA` pour SCLK et CS#), I2C en 30 mA
(Fast-mode Plus), signaux lents en 4 mA, entrées en `IOPadIn`. Validations actives à 1
(`c2p_en`), comme les sorties `*_OE_o` de `TAHX_SOC`. Sans plot : `I2C_RAPPEL_o` (les
plots d'IHP n'ont pas de rappel commandable ; rappels I2C sur la carte, à revoir pour
I3C). DQS est bidirectionnel : masque d'écriture en sortie, RWDS en entrée
(`XA_DQS_i`, `XB_DQS_i` : latence variable des PSRAM, 21 novembre). La carte doit
tirer DQS au niveau bas (flash qui ne le pilote pas).

## Alimentation

Nets `VDD` / `VSS` (cœur 1,2 V) et `IOVDD` / `IOVSS` (plots 3,3 V, reliés par aboutement
dans la couronne). Grille du PDK, anneau du cœur relié aux plots VDD / VSS
(`PDN_CORE_RING_CONNECT_TO_PADS`), puis les peignes de `assemblage/pdn_peigne.tcl` pour
les macros (option B du 18 novembre), leurs broches `VPWR` / `VGND` sur `VDD` / `VSS`
(`PDN_MACRO_CONNECTIONS`, instances `u_soc.u_tahx_1.*`).

## SDC (`tahx_puce.sdc`)

- `clk` sur `p_clk/p2c` (27,5 ns), `tck` sur `p_tck/p2c` (100 ns), asynchrones
  (traversée par `CMD_BASCULE` resynchronisée, données stables) ; incertitude 0,5 / 0,1,
  sans derate, rien sur la propagation (voir `assemblage/LISEZMOI.md`).
- xSPI : E/S à 30 % de la période depuis une horloge virtuelle `clk_ext` de latence 5 ns
  (comme `LAT_SOMMET`), charge 5 pF. Le vrai budget xSPI (horloge générée sur SCLK,
  temps des mémoires, plots : 3,7 à 4,2 ns de `c2p` à `pad` à 5 pF au coin lent en 16 mA)
  reste à faire. En attendant (STA du 21 novembre) : SCLK, horloge des mémoires sortie
  d'une bascule du front descendant (centrée sur les données), en faux chemin ; pas de
  maintien sur les sorties xSPI (DQ et CS# changent à 13,75 ns des fronts de SCLK).
- Sorties lentes (UART_TX, GPIO, SCL, SDA, MEM_RESET#) : 30 % en setup, sans maintien.

## Réparations après le routage global

`generer_puce.py` met `RUN_POST_GRT_DESIGN_REPAIR` et `RUN_POST_GRT_RESIZER_TIMING` à
vrai, comme les configurations des macros (faux par défaut dans LibreLane : sans eux,
ni slew ni hold ne sont réparés sur les fils du routage global, et `--marge-hold` est
sans effet). `--sans-reparations-grt` les laisse à faux.
- RESET, UART_RX, GPIO, SCL, SDA : faux chemins depuis le plot (deux bascules de
  resynchronisation derrière chaque entrée).
- JTAG : TMS, TDI, TDO à 30 % de la période de TCK.

## Remplissage (`remplissage/`)

Le remplissage du PDK laisse Metal2 à Metal4 sous 25 % (MxFil.h) dans les fenêtres de
800 µm routées (cellules du SoC, intérieur des macros) : ses carrés n'entrent que dans
des couloirs libres de 3,3 µm au moins. `remplissage/remplir.py`, `remplissage_activ.lym` (Activ
et GatPoly : règles et motifs du PDK, seulement entre le cœur et l'anneau de garde, par
bandes ; la macro du PDK, à plat sur toute la puce, dépasse 56 Go ; `--activ-partout`
pour remplir aussi le cœur, en mode hiérarchique, très lent) et `remplissage_metal.lym` : Metal1 et TopMetal1 inchangés ; Metal2 à
Metal4, grands carrés du PDK centrés, puis barres de 1 × 12, 8 puis 4 µm dans le sens
préféré de la couche (`--barres-remplissage 12,8,4`, 0 pour sans) et carrés de 1 µm, à 0,42 µm les uns des
autres, origine choisie par îlot : ils entrent dans les couloirs de 1,84 µm. Écart au métal
dessiné : 0,42 µm (`--ecart-remplissage`, plus grand pour moins de capacité ajoutée) ;
origine des motifs : multiple par défaut (`--origine-remplissage multi`), `auto` (une par
îlot) ou `fixe` si c'est trop lent ; `--remplissage pdk`
pour le script du PDK. Avant le remplissage de TopMetal1, les encoches de moins de
1,64 µm laissées par le routeur dans un même fil (TM1.b) sont comblées. Ces réglages sont écrits dans `remplissage/reglages.json` (non
suivi), que `remplir.py` lit : toutes les versions de LibreLane n'acceptent pas
`KLAYOUT_FILLER_DEFINES`. Essai hors flux :

```
klayout -b -zz -r remplissage/remplir.py -rd output_file=rempli.gds -rd no_activ entree.gds
```

## DRC KLayout hors flux (`drc_puce.sh`)

Le DRC KLayout dans LibreLane ne finit pas sur la puce (calcul de connectivité de
toute la puce, un seul cœur) : `--var RUN_KLAYOUT_DRC=false` dans le flux, puis

```
./drc_puce.sh runs/<run>/final/gds/tahx_puce.gds --mp 6
```

Règles minimales d'IHP (`--minimum_drc`), sans la densité (vérifiée par le flux), jeu
copié dans `drc/<date>/jeu` où seule la connectivité, inutile en DRC minimal, est
sautée ; résumé dans `drc/<date>/min.resume.txt`. `--complet` (toutes les règles, jeu
intact), `--antennes`.

## Budget d'E/S xSPI (`budget_xspi/`)

SCLK en horloge générée sur le port, et DQ, DQS, CS# contraints par rapport à ses deux
fronts, avec les temps des mémoires et de la carte de `budget_xspi/memoires.json`.
Explications et choix des mémoires : `NOTE_AVANT_FABRICATION_TAHX.md` § 1.

```
python3 budget_xspi/budget_xspi.py sdc                 # écrit tahx_puce_xspi.sdc
python3 budget_xspi/budget_xspi.py pente --pdk $PDK_ROOT
python3 generer_puce.py ... --sdc-xspi                  # STA de signature avec ce SDC
# STA seule : --with-initial-state <étape STAPostPNR du run>/state_in.json
#             --from OpenROAD.STAPostPNR --to OpenROAD.STAPostPNR
python3 budget_xspi/budget_xspi.py marges runs/<run>/<NN>-openroad-stapostpnr
```

`tahx_puce_xspi.sdc` est généré : modifier `memoires.json`, puis relancer `sdc`.

## Balayage des plots (`plots.py --bsr --bsdl`)

`plots.py --bsr` écrit `vhdl_SoC/S14a_SOC_BSR_TABLE.vhd` (cellules du BSR) et
`vhdl_SoC/S15_TAHX_SOC.vhd` (`TAHX_SOC` = noyau + BSR) depuis le brochage ; `--bsdl` écrit
`tahx_puce.bsdl` et le contrôle (`verifier_bsdl`). Chaîne : `ORDRE_BSR`, tour des plots de
TDI à TDO. Brochage du boîtier : `broche()`, hypothèse de câblage direct à confirmer.
Après un changement du brochage : `plots.py --bsr --bsdl`, puis `extraire_soc.sh`.

## Contrôles faits sans LibreLane (18 novembre)

- `extraire_soc.sh` : boîtes noires identiques à celles de l'assemblage (8 macros).
- Synthèse Yosys de `tahx_puce` avec les `.lib` des cellules et des plots : 64 plots
  gardés (6 `IOPadIn`, 18 `InOut16mA`, 2 `InOut30mA`, 8 `InOut4mA`, 1 `Out4mA`,
  6 `TriOut16mA`, 3 `TriOut4mA`, 20 alimentations), `check -assert` sans erreur, macros
  nommées `u_soc.u_tahx_1.u_core.u_stack`, etc. (noms de `MACROS` et de
  `PDN_MACRO_CONNECTIONS`).
- Pas de STA : à lire dans le run (pire chemin attendu : celui de l'assemblage, +0,108 ns
  au coin lent, et le tour EXEC → attributs → cache → READY de la passation, § 5.2).

## Premier essai proposé

`generer_puce.py` saute LVS, DRC Magic / KLayout, antennes KLayout et
`OpenROAD.RepairAntennas` (comme l'assemblage) ; `--verif` garde les vérifications.
À lire : `PadRing` (plots placés, coins, remplissage), `GeneratePDN` (lignes `[PEIGNE]`,
`check_power_grid`), STA après routage (coins lent et rapide), `KLayout.SealRing`,
`KLayout.Density`.
