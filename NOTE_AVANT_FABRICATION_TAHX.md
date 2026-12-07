# TAHX_SOC : trois points à régler avant la fabrication (29 novembre 2026 ; révisé le 4 décembre, § 4 bis, et le 7 décembre)

Note d'explication pour la puce vérifiée du 28-29 novembre (`RUN_2026-11-28c_antennes`,
PASSATION_SOC_TAHX.md § 5.14). Elle porte sur trois points restés ouverts : le budget
d'E/S xSPI, le délai de garde xSPI, le registre de balayage des plots (BSR) et son
fichier BSDL. Sources : ARCHI_SOC_TAHX.md § 4.4, § 5.1 et § 7 ; `vhdl_SoC/LISEZMOI.md` ;
en-têtes de `S2_XSPI_CONTROLLER.vhd`, `S3_XSPI_PHY.vhd`, `S8_JTAG_TAP.vhd`,
`S13_TAHX_SOC.vhd` ; `pnr_InO/puce/tahx_puce.sdc` ; `pnr_InO/puce/plots.py`.

## En bref

| point | ce que c'est | état | change le silicium ? | avant fabrication |
|---|---|---|---|---|
| Budget d'E/S xSPI | prouver par la STA que les mémoires reçoivent DQ et CS# avec les marges de leur fiche technique, et que TAHX reçoit leurs octets dans sa fenêtre d'échantillonnage | **fait : passe avec SAMPLE = 1**, aux trois coins, à 28,7 ns puis sur le dessin à déposer (31,25 ns, BSR compris) (§ 1.6) ; mémoires choisies (§ 1.7) | non pour la flash IS25LX et la PSRAM APS ; oui pour l'OctalRAM ISSI (format d'adresse) | tampon sur SCLK sur la carte ; démarrage SPI 1S et CS# haut au banc |
| Délai de garde xSPI | un compteur qui termine en faute une transaction qui ne finit pas | pas fait ; prévu quand le PHY devait attendre DQS | non, si on retient la recommandation | **décidé (29 nov.) : garde dans le logiciel** ; un banc « mémoire débranchée » |
| BSR et BSDL | chaîne de balayage IEEE 1149.1 entre le cœur et les plots, et sa description pour les outils de test | TAP fait (instructions décodées) ; **chaîne absente** (`BSR_TDO_i` à 0) | **oui** : nouvelle logique au sommet, donc placement et routage de la puce à refaire | **décidé le 29 nov. (reporté), repris le 4 déc. : fait** (§ 4 bis) ; nouveau dessin |

Seul le BSR obligeait à refaire le dessin. Reporté le 29 novembre, il a été fait le
4 décembre avec le contrôleur étendu ; le dessin vérifié du 7 décembre les contient
(§ 4 bis). Ce qui reste : § 4 bis et § 4.

---

## 1. Le budget d'E/S xSPI, avec une horloge générée sur SCLK

### 1.1 De quoi il s'agit

La STA de la puce vérifie les chemins **entre bascules de la puce**. Aux plots xSPI, la
« bascule » de l'autre côté est dans la mémoire : celle-ci échantillonne DQ et CS# sur
les fronts de SCLK. Elle exige que la donnée soit stable pendant `tIS` avant le front
(établissement) et `tIH` après (maintien). En lecture, elle pose ses octets entre
`tCLQX` (sortie encore tenue) et `tCLQV` (sortie valide) après chaque front de SCLK.
Le budget d'E/S consiste à donner ces chiffres à la STA, dans le bon repère de temps,
pour qu'elle calcule de vraies marges aux trois coins.

### 1.2 Ce que fait le SDC aujourd'hui, et pourquoi c'est insuffisant

`tahx_puce.sdc` contraint les E/S xSPI à 30 % de la période (`IO_FRAC`), comptés
depuis une horloge virtuelle `clk_ext` de latence 5 ns. Il met SCLK en faux chemin et
coupe le maintien des sorties xSPI. C'était le bon choix pour fermer le cœur : ces
contraintes donnent un ordre de grandeur. Mais elles ne disent rien de ce que voit la
mémoire :
- le repère est faux : la mémoire ne voit pas `clk_ext`, elle voit **SCLK**, qui sort
  de la puce par le même genre de chemin que DQ (bascule, plot, piste) ;
- SCLK, en faux chemin, n'est contrôlé par rien ;
- le maintien coupé, une sortie trop rapide par rapport à SCLK ne serait pas vue.

### 1.3 Le principe : une horloge générée sur SCLK

En octal DTR (`S3_XSPI_PHY.vhd`), DQ change au **front montant** de CLK. SCLK bascule
au **front descendant**, par une bascule dédiée (`sclk_f`). Chaque front de SCLK tombe
donc au milieu de l'octet, T/2 après son changement. À 28,7 ns, cela fait
**T/2 = 14,35 ns** de part et d'autre du front.

On déclare SCLK comme une **horloge générée**, divisée par 2 depuis les fronts
descendants de `clk`, et propagée jusqu'au port `XA_SCLK` / `XB_SCLK`. On contraint
ensuite DQ, CS# et DQS **par rapport à elle**, sur ses deux fronts (DTR) :
`set_output_delay` avec `tIS` / `-tIH`, `set_input_delay` avec `tCLQV` / `tCLQX` plus
la piste.

L'intérêt est physique. SCLK et DQ partent de la même horloge interne : **la latence
de l'arbre d'horloge, commune aux deux, s'annule**. Il ne reste que les écarts entre
les deux chemins : arrivée de l'horloge sur les deux bascules, temps de sortie des
bascules, fils, plots de 16 mA sous la charge, pistes de la carte. La STA les calcule
aux trois coins. C'est aussi pourquoi la latence `LAT_EXT` = 5 ns de `clk_ext`
disparaît du problème.

### 1.4 Le budget, chemin par chemin

Notations : `d_X` = retard du chemin de X, depuis le front de CLK sur sa bascule
jusqu'à la broche de la mémoire (horloge, bascule, fils, plot, piste) ; `d_ret` =
retard de retour, de la broche de la mémoire à la bascule de capture (piste, plot
d'entrée, fils).

**Écriture (sorties DQ, CS#, RWDS-masque), octal DTR.** La mémoire échantillonne au
front de SCLK, T/2 après le changement de DQ :
- établissement : `T/2 − (d_DQ − d_SCLK) ≥ tIS`
- maintien : `T/2 − (d_SCLK − d_DQ) ≥ tIH`

Avec 14,35 ns de demi-période, il faudrait plusieurs ns d'écart entre SCLK et DQ pour
manquer. Le danger est un écart systématique : un plot ou une piste plus lent sur SCLK,
ou le multiplexeur du BSR sur un seul des chemins (§ 3).

**Lecture (entrées DQ, DQS), SAMPLE = 1.** L'octet du créneau k est posé par la mémoire
après le front de SCLK de ce créneau (`ck + T/2 + d_SCLK`). Il est échantillonné au
front descendant `ck + 1,5 T`. En notant `t = d_SCLK + tCLQ + d_ret` l'aller-retour :
- établissement : `d_SCLK,max + tCLQV + d_ret,max + t_su ≤ T`
- maintien : `d_SCLK,min + tCLQX + d_ret,min ≥ t_h`

Le tableau SAMPLE de `vhdl_SoC/LISEZMOI.md` (« 0 < t < T ») en est la version idéale.
Le budget y ajoute l'établissement et le maintien de la bascule de capture, et la
dispersion entre les coins. Ici, contrairement à l'écriture, la latence d'horloge ne
s'annule pas tout à fait : SCLK part de `sclk_f` et la capture se fait sur d'autres
bascules. La STA prend l'écart en compte d'elle-même.

**SPI 1S (démarrage).** C'est la même chose à SCLK = CLK/4 (DIV = 1) : beaucoup de
marge, mais **c'est le chemin dont dépend le démarrage**. Il faut le contraindre aussi
(deuxième jeu d'horloges générées, ou analyse par mode avec `set_case_analysis`).

**CS#.** Il faut comparer à la fiche technique :
- `tCSS` / `tCSH` : CS# bas avant le premier front, tenu après le dernier ;
- `tSHSL` : temps haut minimal entre deux transactions ; à vérifier au banc, c'est une
  propriété de l'automate ;
- pour une PSRAM, **`tCEM`** (CS# bas au plus longtemps, à cause du rafraîchissement).
  Une ligne en octal fait environ 60 cycles, soit ≈ 1,7 µs à 28,7 ns, un peu plus avec
  la latence doublée par RWDS.

### 1.5 Pourquoi on s'attend à de la marge, et ce qui peut quand même mal tourner

SCLK = CLK/2 (décision du 18 novembre) donne une demi-période de 14 ns. C'est très
large pour des mémoires prévues pour fonctionner au-delà de 100 MHz. Les vrais risques
sont ailleurs :
1. **La tension et le protocole des mémoires.** Les plots `sg13cmos5l_io` sont en 3,3 V
   (3,0 à 3,6 V). Le modèle des bancs reprend une flash Macronix MX25UM, qui est en 1,8 V.
   Le choix du 29 novembre est au § 1.7 : il fixe les temps, et il a fait apparaître des
   différences de protocole que le modèle des bancs ne voyait pas.
2. **Le choix de SAMPLE.** C'est le réglage de sauvegarde sur le silicium. Le budget doit
   dire, pour chaque coin, quelle plage d'aller-retour chaque valeur de SAMPLE accepte.
   C'est ce tableau qui servira à la carte et au logiciel de démarrage (SAMPLE = 1 au
   RESET).
3. **Le multiplexeur du BSR.** S'il est ajouté (§ 3), il se trouve sur chaque chemin
   plot ↔ cœur : le budget est à refaire sur le nouveau dessin.
4. **DQS.** L'IS25LX pilote DQS en octal DDR quand elle est mise en mode `E7h`, mais pas
   en mode `C7h` ni en SPI. Une résistance de tirage au niveau bas sur la carte reste
   nécessaire (déjà noté au § 5.5 de la passation) : TAHX lit RWDS à la fin de
   l'adresse.

### 1.6 La mise en œuvre (29 novembre, patch 0042)

Dossier `pnr_InO/puce/budget_xspi/` :
- `memoires.json` : les temps des mémoires, leur source et leurs capacités ; le choix des
  mémoires par port et par CS ; les hypothèses de carte (tampon sur SCLK, pistes) ;
- `budget_xspi.py sdc` écrit `tahx_puce_xspi.sdc`. C'est `tahx_puce.sdc` dont la partie
  xSPI est remplacée :
  - SCLK est une horloge générée sur le port (`-edges {2 4 6}` depuis `p_clk/p2c`) ;
  - DQ, DQS et CS# sont contraints par rapport à ses deux fronts, avec les temps des
    mémoires et de la carte ;
  - les charges des plots sont calculées, et les chemins sont rangés en groupes
    `xspi_<P>_sorties`, `xspi_<P>_entrees_desc` (SAMPLE = 1) et `xspi_<P>_entrees_mont`
    (SAMPLE = 0 ; SAMPLE = 2 s'en déduit par un cycle de plus) ;
- `budget_xspi.py pente` donne la pente de SCLK au plot, d'après la bibliothèque d'IHP,
  et la compare à l'exigence des mémoires ;
- `budget_xspi.py marges <étape STA>` lit les rapports de la STA et donne, par port et par
  coin, les marges vues par la mémoire et les valeurs de SAMPLE sûres ;
- `generer_puce.py --sdc-xspi` : STA de signature avec `tahx_puce_xspi.sdc`. Le placement
  et le routage gardent `tahx_puce.sdc`.

L'horloge générée sans nom de bascule a été essayée avec OpenSTA, sur une netlist
d'essai faite des cellules et des plots d'IHP. Cette netlist reprend le PHY : `sclk_f`
au front descendant, `sclk_s`, le multiplexeur, et la prise par `f1` et `r1`. OpenSTA
retrouve seul le chemin de `sclk_f` (celui des fronts descendants), à travers le
multiplexeur et le plot. La latence de SCLK y comprend donc l'arbre, la bascule et le
plot sous sa charge. Les relations calculées sont les bonnes : sortie T/2 avant le
front suivant ; entrée prise à T (SAMPLE = 0) ou à 1,5 T (SAMPLE = 1). Le SDC complet
se charge sans erreur.

Commandes, sur le dessin actuel (STA seule) :
```
cd pnr_InO/puce
python3 budget_xspi/budget_xspi.py sdc
python3 budget_xspi/budget_xspi.py pente --pdk $PDK_ROOT
python3 generer_puce.py --decale ino_exec_arith=0,-120 \
   --molle 3730,1609,5231,1897 --molle 5055,1897,5231,2369 --verif --sdc-xspi
E=$(ls -d runs/RUN_2026-11-28c_antennes/*-openroad-stapostpnr | tail -1)
python3 -m librelane config_puce_v11h.yaml --run-tag RUN_2026-11-29_budget_xspi \
   --with-initial-state $E/state_in.json --from OpenROAD.STAPostPNR --to OpenROAD.STAPostPNR
python3 budget_xspi/budget_xspi.py marges runs/RUN_2026-11-29_budget_xspi/*-openroad-stapostpnr
```
Des violations dans `xspi_*_entrees_mont` sont attendues : c'est la géométrie de
SAMPLE = 0. `marges` les range par valeur de SAMPLE.

Non couvert : le démarrage en SPI 1S (SCLK par `sclk_s`, CLK / 4, un bit par front). Ses
marges sont plus de quatre fois plus larges, mais il reste à vérifier à part.

**Résultat (29 novembre au soir, `RUN_2026-11-29_budget_xspi`).** Dessin de
`RUN_2026-11-28c_antennes`, 28,7 ns. Port A : IS25LX512M et IS66WVO32M8BLL ; port B :
IS66WVO32M8BLL. Carte : tampon sur SCLK de 1 à 4 ns, pistes de 0,05 à 0,5 ns.

| coin | port | sorties (étab. / maint.) | SAMPLE = 1 (étab. / maint.) | SAMPLE = 0 | SAMPLE = 2 |
|---|---|---|---|---|---|
| lent | A | **+0,11** / +5,69 | +7,62 / +8,86 | étab. −6,78 | maint. −5,44 |
| lent | B | +5,31 / +7,29 | +8,81 / +7,48 | étab. −5,68 | maint. −6,80 |
| typique | A | +2,65 / +6,45 | +11,07 / +6,02 | étab. −3,33 | maint. −8,28 |
| typique | B | +7,38 / +7,94 | +11,83 / +5,15 | étab. −2,62 | maint. −9,13 |
| rapide | A | +4,23 / +6,79 | +12,87 / +4,66 | étab. −1,52 | maint. −9,66 |
| rapide | B | +8,66 / +7,86 | +13,36 / **+4,08** | étab. −1,03 | maint. −10,23 |

- **Le budget passe à 28,7 ns sur le dessin actuel, avec SAMPLE = 1** (la valeur au
  RESET), aux trois coins et sur les deux ports. Les entrées ont au moins 7,6 ns de
  marge d'établissement et 4,1 ns de maintien : l'aller-retour peut s'allonger de 7 ns
  (carte, tampon plus lent) ou raccourcir de 4 ns sans sortir de la fenêtre.
- **SAMPLE = 0 et SAMPLE = 2 ne conviennent pas.** L'aller-retour dépasse T/2 au pire,
  ce qui exclut SAMPLE = 0. Il reste sous T/2 au mieux, ce qui exclut SAMPLE = 2. C'est
  la géométrie attendue du PHY ; SAMPLE reste un réglage de secours si la carte
  s'écarte beaucoup des hypothèses.
- **Seule marge serrée :** `XA_CS0_N` au coin lent, +0,11 ns. Elle vient de la contrainte
  de 6,75 ns prise pour CS# (`tSHCH` de l'IS25LX en DDR : CS# haut avant le front
  suivant). Or SCLK s'arrête quand CS# remonte, et le front suivant n'arrive qu'après une
  nouvelle descente de CS#. La vraie exigence à la descente est `tSLCH` = 4 ns, ce qui
  donnerait environ +2,9 ns. La valeur gardée est pessimiste, et elle passe quand même.
- La pente de SCLK impose le tampon sur la carte (§ 1.7, point 2).

**Résultat sur le dessin à déposer (7 décembre, `RUN_2026-12-06_budget_xspi`).** Dessin
de `RUN_2026-12-06_17-49-09` : BSR (multiplexeur sur chaque chemin plot ↔ cœur),
contrôleur étendu, **31,25 ns**. Mêmes mémoires et même carte que ci-dessus.

| coin | port | sorties (étab. / maint.) | SAMPLE = 1 (étab. / maint.) | SAMPLE = 0 | SAMPLE = 2 |
|---|---|---|---|---|---|
| lent | A | **+4,23** / +7,24 | +10,68 / +8,67 | étab. −5,16 | maint. −6,86 |
| lent | B | +7,29 / +8,10 | **+9,64** / +7,85 | étab. −6,07 | maint. −7,70 |
| typique | A | +5,64 / +7,78 | +13,95 / +5,89 | étab. −1,85 | maint. −9,65 |
| typique | B | +8,99 / +8,91 | +13,29 / +5,38 | étab. −2,41 | maint. −10,17 |
| rapide | A | +6,57 / +8,13 | +15,63 / +4,56 | étab. −0,10 | maint. −11,01 |
| rapide | B | +10,05 / +9,11 | +15,21 / **+4,23** | étab. −0,46 | maint. −11,34 |

- **Le budget passe avec SAMPLE = 1**, aux trois coins et sur les deux ports, plus
  largement qu'à 28,7 ns : la pire sortie (`XA_CS0_N`, coin lent, même contrainte
  pessimiste de CS#) passe de +0,11 à +4,23 ns ; le multiplexeur du BSR ne coûte rien de
  visible. Les entrées tolèrent 9,6 ns d'allongement et 4,2 ns de raccourcissement de
  l'aller-retour.
- SAMPLE = 0 et 2 restent exclus (SAMPLE = 0 presque juste au coin rapide seulement).
- 25 max slew dans cette STA : les plots xSPI sous la charge des mémoires (pente de
  SCLK, § 1.7).

Restent :
- le démarrage en SPI 1S ;
- au banc, l'écart minimal de CS# haut entre deux transactions (`tSHSL` 12 ns pour la
  flash, `tRWR` 36 ns pour l'OctalRAM, 18 ns pour l'APS) ;
- si la PSRAM est l'APS12808L-3OBM, une STA de contrôle avec elle dans `memoires.json` :
  20 pF sur DQ au port A, à la limite du plot 16 mA.

### 1.7 Mémoires de référence (29 novembre)

| | flash, port A CS0 | PSRAM, port A CS1 et port B CS0 |
|---|---|---|
| pièce | **ISSI IS25LX512M** (3 V, 512 Mbit) | **ISSI IS66WVO32M8BLL** (3 V, 256 Mbit) ou **AP Memory APS12808L-3OBM** (2,7 à 3,6 V, 128 Mbit) |
| établissement / maintien DQ (DTR) | 0,7 / 0,7 ns | 0,6 / 0,6 ns ; APS 1,1 / 1,1 ns |
| donnée valide / tenue après SCLK | ≤ 6 ns (12 pF) / ≥ 2 ns | ≤ 6,5 / ≥ 1 ns ; APS ≤ 6,1 ns (tDQSCK + tDQSQ) |
| CS# avant / après SCLK, CS# haut | 4 (6,75 en DDR avant le front suivant) / 2 ns, 12 ns (50 après une écriture) | 3 / 2 ns, 36 ns (`tRWR`) ; APS 2,5 / 2,5 ns, 18 ns |
| CS# bas au plus | — | 4 µs jusqu'à 85 °C, 1 µs à 105 °C ; APS 8 µs / 3 µs |
| pente minimale de SCLK | **1,1 V/ns (DDR), 1,3 V/ns (SDR)** | — |
| capacités (horloge / CS# / DQ) | 10 / 9 / 8 pF | 4,5 / 4,5 / 4 pF ; APS 8 / 8 / 10 pF |
| commande en octal | code + code répété (`CMD_INV` = 0), adresse sur 4 octets | ISSI : code + **00h**, adresse **ligne / colonne** ; APS : un octet (le deuxième front est ignoré), adresse linéaire |
| ordre des octets en DTR | naturel | permutés deux à deux (sans effet pour une RAM) |

Constats :
1. **IS25LX512M : compatible avec le RTL actuel.**
   - Démarrage en SPI : `03h`, adresse sur 3 octets, jusqu'à 54 MHz.
   - Passage en octal DDR : `06h`, puis `81h` à l'adresse 0 avec `E7h`.
   - Les cycles d'attente se règlent dans le VCR, à l'adresse 01h.
   - Le correcteur d'erreurs est coupé par défaut : on peut reprogrammer.

   Les flashs Macronix (MX25LM, MX66LM) sortent les octets **permutés par paires en DTR**
   (`D1 D0 D3 D2`), mais pas en SPI. Le démarrage, lu en SPI, et le reste, lu en DTR, ne
   verraient pas les mêmes octets. La MX66LM2G45G a de plus quatre puces empilées, donc
   32 / 45 pF : écartée.
2. **Pente de SCLK : un tampon rapide sur SCLK est nécessaire sur la carte.** Au coin
   lent, d'après la bibliothèque des plots, le plot 16 mA ne tient 1 V/ns que jusqu'à
   environ 6 pF. Avec la flash et une PSRAM sur le même SCLK (16,5 pF), on obtient
   0,40 V/ns au coin lent et 0,68 V/ns au typique. Le tampon ajoute 1 à 4 ns sur SCLK
   seul, et le budget le compte.
3. **L'OctalRAM ISSI n'est pas utilisable derrière le cache avec le contrôleur actuel.**
   - Elle veut `00h` en second octet de commande.
   - Son adresse est en ligne / colonne avec des bits réservés : `{0, RA14..8}`, `RA7..0`,
     `{CA9..4, x, x}`, `{x x x x, CA3..0}`. Avec le décalage linéaire envoyé, les bits
     d'adresse 9 à 4 seraient ignorés.
   - Sa latence se compte depuis la capture de l'adresse de ligne.
   - `tRWR` = 36 ns, alors que le PHY peut ne relever CS# que pendant un cycle.

   Pour l'utiliser, il faut un format d'adresse ISSI et un second octet nul, choisis par un
   bit de configuration (quelques multiplexeurs), et un cycle de CS# haut en plus si le
   banc le montre. C'est du RTL, donc un nouveau dessin : à grouper avec le BSR. Sans
   nouveau dessin, l'**APS12808L-3OBM** convient, en latence fixe (MR0[5] = 1).
4. **Charges.** Sur le port A, flash et APS sur DQ donnent 8 + 10 + 2 = 20 pF : c'est la
   limite caractérisée du plot 16 mA. Avec l'OctalRAM ISSI, 14 pF.

### 1.8 Pourquoi chaque mémoire a son format

Il existe une norme, JEDEC JESD251 (xSPI), avec le JESD216 (SFDP) qui permet à une flash
de décrire ses propres paramètres. Le profil 1.0 vise les flashs NOR en 8D-8D-8D. Mais
même ce profil laisse des choix au fabricant :
- le second octet de commande peut être une répétition, un complément ou un code libre
  (« repeat, invert, hex ») ;
- le nombre de cycles d'attente et la façon de passer en octal varient d'une pièce à
  l'autre.

Macronix y ajoute sa permutation des octets en DTR. Pour les PSRAM, il n'y a pas de
format commun :
- HyperBus (profil 2.0 de JESD251), avec des adresses en mots de 16 bits ;
- Xccela (AP Memory), adresse linéaire ;
- OctalRAM d'ISSI, en ligne / colonne.

C'est pourquoi les contrôleurs du commerce ont un réglage « type de mémoire ». Le nôtre
a déjà `CMD_INV`, LATENCE et LAT_VAR. Il lui manquerait un format d'adresse (linéaire,
ligne / colonne ISSI, mots de 16 bits) et un second octet de commande au choix. On
pourrait les ajouter lors d'un nouveau dessin, et le modèle des bancs devrait suivre
chaque format.

---

## 2. Le délai de garde xSPI

### 2.1 Ce que prévoyait l'architecture

ARCHI § 4.4 : « Une PSRAM absente ou mal configurée, ou un DQS qui ne vient pas, ne
doit jamais bloquer TAHX ». Un compteur par transaction, réglable par registre, devait
terminer la transaction en faute :
- en remplissage d'une ligne, faute précise par `D_FAULT` / `I_FAULT` ;
- en réécriture d'une victime (que le cache n'examine pas), registre d'état collant
  avec l'adresse, et interruption.

Ce besoin venait du PHY prévu à l'origine : SCLK = CLK, capture des octets **sur les
fronts de DQS**. Si DQS ne vient jamais, une FIFO de réception attend indéfiniment.

### 2.2 Ce qui a changé le 18 novembre

Le PHY retenu (SCLK = CLK/2, échantillonnage par CLK à un instant fixe réglé par
SAMPLE) **n'attend plus aucun signal externe**. La longueur d'une transaction est fixée
par l'automate (`S2_XSPI_CONTROLLER.vhd`) :
- commande, adresse ;
- attente de LATENCE cycles, doublée **une fois au plus** si RWDS = 1 et LAT_VAR ;
- 32 octets.

RWDS, seule entrée qui agit sur le déroulement, ne fait qu'allonger l'attente d'une
durée bornée. Les autres attentes de l'automate sont internes : la collecte des
quatre mots d'une ligne, garantie par la matrice ; le PHY occupé. **Une mémoire
absente ne peut donc pas bloquer TAHX** : les octets lus sont ce que porte le bus
(niveau des résistances de tirage de la carte, ou bruit si le bus flotte). Un compteur
de garde dans ce contrôleur ne pourrait jamais déclencher, sauf erreur de conception de
l'automate. Il ne servirait à rien.

### 2.3 Ce qui reste du besoin

Le danger n'est plus le blocage, c'est la **lecture silencieuse de valeurs fausses** :
1. **Mémoire absente ou muette au démarrage.** Le cœur lit un bloc de démarrage de
   « 0xFF » (bus tiré au niveau haut) ou de 0, et doit s'arrêter : arrêt terminal sur
   un bloc invalide ou sur un vecteur nul (ARCHI § 5.1). Le TAP reste disponible (accès
   par `HALT_ON_RESET`, registres, mode indirect). C'est à vérifier au banc pour les deux
   niveaux de tirage.
2. **Attente de fin d'effacement ou de programmation** (bit WIP lu par la commande
   `05`, en mode indirect). Si la flash ne répond pas et que DQ est tiré au niveau haut,
   WIP se lit 1 pour toujours : **c'est la boucle logicielle qui se bloque**. Le délai
   de garde passe donc dans le logiciel : chaque boucle d'attente a son compteur et rend
   une erreur.
3. **Détection d'une mémoire présente** : lecture de l'identifiant JEDEC (`9F`) en mode
   indirect, et ETAT bit 4 (niveau de RWDS, tiré au niveau bas sur la carte). Les deux
   existent déjà dans le RTL.

### 2.4 Recommandation et à faire avant la fabrication

1. **Décision (Vincent)** : délai de garde matériel sans objet pour le PHY CLK/2. On le
   reprendra **avec** une future capture sur DQS (SCLK = CLK), où il redevient
   indispensable. Mettre à jour ARCHI § 4.4 et la ligne « A venir : délai de garde » de
   `S2_XSPI_CONTROLLER.vhd` et de `vhdl_SoC/LISEZMOI.md`.
2. **Banc `S2_XSPI` ou `S13_TAHX_SOC`, scénario « mémoire débranchée »** : DQ tiré au
   niveau haut, puis au niveau bas, DQS au niveau bas. Vérifier que les transactions se
   terminent (pas de blocage), que le démarrage s'arrête proprement et que le TAP reste
   utilisable. Les fautes injectées doivent être vues, comme pour les autres bancs.
3. **Carte** : niveau défini sur DQ par des résistances de tirage (le choix du niveau
   fixe ce que lit le logiciel), tirage au niveau bas sur DQS. Les plots d'IHP n'ont
   pas de tirage commandable (`plots.py`).
4. **Logiciel de démarrage et chargeur** : un délai de garde dans chaque boucle
   d'attente (WIP, identifiant).

Si l'on tient malgré tout à une garde matérielle, il faudrait une autre fonction : par
exemple un contrôle que l'identifiant ou un motif connu est lu au démarrage. Ce serait
du RTL en plus, donc un dessin à refaire. Je ne le recommande pas.

---

## 3. Les cellules BSR et le fichier BSDL

### 3.1 Rappel : IEEE 1149.1 en trois pièces

1. **Le TAP** : automate à 16 états piloté par TCK et TMS, registre d'instruction (IR),
   TDI vers TDO.
2. **Le registre de balayage (Boundary Scan Register, BSR)** : une chaîne de cellules
   placées **entre le cœur et chaque plot de signal**. Chaque cellule peut :
   - capturer la valeur qui passe (instruction `SAMPLE/PRELOAD`), sans gêner le
     fonctionnement ;
   - décaler la chaîne de TDI à TDO ;
   - pendant `EXTEST`, imposer au plot la valeur chargée, à la place de celle du cœur.
3. **Le fichier BSDL** (Boundary Scan Description Language, un sous-ensemble de VHDL) :
   il décrit la puce aux outils de test (sondes JTAG, testeurs de cartes). On y trouve la
   longueur et les codes de l'IR, l'IDCODE, et **l'ordre et le rôle de chaque cellule
   du BSR**, avec la broche du boîtier à laquelle elle correspond.

La norme rend obligatoires `BYPASS`, `SAMPLE/PRELOAD` et `EXTEST` (avec le BSR qui
va avec) ; `IDCODE` est recommandée. Pourquoi c'était voulu dès le premier silicium
(décision du 6 novembre) :
- **tester les soudures et la carte**, notamment les 24 liaisons vers les mémoires ;
- **voir les plots** pendant le fonctionnement (`SAMPLE` : SCLK bascule-t-il ? CS#
  descend-il ?) ;
- **piloter une mémoire à la main** par `EXTEST` (lent, mais indépendant du contrôleur
  xSPI), par exemple pour lire l'identifiant d'une flash si le contrôleur ou le
  démarrage ne marchent pas.

### 3.2 État actuel

- **TAP fait** (`S8_JTAG_TAP.vhd`) : IR de 4 bits capturé `0001`.
  - Codes : `0000` EXTEST, `0001` IDCODE (instruction par défaut, `0x1ADA8301`),
    `0010` SAMPLE/PRELOAD, `1000` à `1011` DBG_CONTROL, DBG_ADDRESS, DBG_DATA,
    DBG_STATUS ; les autres, dont `1111`, BYPASS.
  - Pas de TRST# : cinq TCK avec TMS = 1, ou RESET de la puce.
  - Le TAP fournit déjà les commandes de la chaîne : `BSR_CAPTURE_o`, `BSR_SHIFT_o`,
    `BSR_UPDATE_o`, `EXTEST_o`, et lit `BSR_TDO_i`.
- **Chaîne absente** : dans `S13_TAHX_SOC.vhd`, ces sorties sont `open` et
  `BSR_TDO_i => '0'`. Dans le silicium actuel :
  - `SAMPLE/PRELOAD` et `EXTEST` sélectionnent une chaîne vide qui rend des 0 ;
  - `EXTEST` ne change rien aux plots (sans danger, mais sans effet) ;
  - **la puce n'est pas conforme à 1149.1**, et aucun BSDL honnête ne peut la décrire
    comme telle ;
  - les fonctions de débogage (`DBG_*`) ne sont pas touchées.

### 3.3 Ce qu'il faut construire

**Les cellules** (ARCHI § 5.1) : une par entrée, deux par sortie à trois états
(donnée et validation), trois par plot bidirectionnel. Les quatre plots JTAG n'en ont
pas (la norme les exclut). Décompte sur le brochage de `plots.py` :

| plots | nombre | cellules |
|---|---|---|
| bidirectionnels : XA_DQ0-7, XA_DQS, XB_DQ0-7, XB_DQS, SCL, SDA, GPIO0-7 | 28 | 84 (entrée, sortie, validation) |
| sorties à trois états : XA_CS0/1#, XA_SCLK, XB_CS0/1#, XB_SCLK, MEM_RESET_A/B# | 8 | 8 données + 5 validations (les validations partagées dans le RTL le restent : CS# d'un port, MEM_RESET#) |
| sortie simple : UART_TX | 1 | 1 |
| entrées : UART_RX, RESET, CLK | 3 | 3 (**CLK et RESET en observation seule**) |
| **total** | | **101 cellules** |

**Structure d'une cellule de sortie (type BC_1 des BSDL).** Une bascule de
capture-décalage dans le domaine TCK. Une bascule de mise à jour (`UPDATE`), qui tient
la valeur pendant le décalage. Un multiplexeur qui choisit cœur ou valeur de mise à
jour quand `EXTEST_o` = 1. Les cellules d'entrée n'ont que la capture-décalage, et un
multiplexeur si l'on veut aussi un `INTEST` (non prévu). En tout, environ 100 bascules
de capture, environ 70 de mise à jour et 70 multiplexeurs : petit devant les quelque
30 000 cellules du SoC.

**Points de conception :**
- **CLK en observation seule** : la cellule prend une copie de `p_clk/p2c`, sans rien
  insérer sur le chemin de l'horloge. Même chose pour RESET, qui remet aussi le TAP à
  zéro (asynchrone).
- **Valeurs sûres** : au RESET du TAP, les bascules de mise à jour des validations
  sont à 0 (plots en haute impédance). Un `EXTEST` sans préchargement ne provoque
  ainsi pas de conflit sur le bus des mémoires. `SAMPLE/PRELOAD` précède normalement
  `EXTEST`.
- **Ordre de la chaîne = ordre des plots autour de la puce**, pour que le routeur ne
  tire pas de longs fils, de TDI (est) jusqu'à TDO. Le plus sûr est de **générer la
  chaîne et le BSDL à partir de `plots.py`**, déjà la seule source du brochage
  (entité VHDL `BSR` produite par `plots.py --bsr`, par exemple).
- **Où la mettre** : dans `TAHX_SOC`, entre les triplets (sortie, validation, entrée)
  et les ports vers les plots. Elle est alors simulée par GHDL dans `S13_TAHX_SOC`, et
  extraite avec le reste par `extraire_soc.sh`.
- **Timing** : le multiplexeur est sur chaque chemin plot ↔ cœur, donc dans le budget
  xSPI (§ 1). Les bascules du BSR sont dans le domaine TCK, déjà déclaré au SDC.
  `EXTEST_o` pilote les multiplexeurs : c'est un signal statique pendant le
  fonctionnement normal (faux chemin ou `set_case_analysis 0` pour la STA de
  fonctionnement).
- **Banc** : dans `S13_TAHX_SOC`, `SAMPLE` pendant une transaction xSPI (valeurs
  capturées = plots), `PRELOAD` puis `EXTEST` (plots pilotés, validations sûres au
  départ), décalage de la longueur exacte (101) avec un motif reconnaissable, retour au
  fonctionnement normal. Fautes injectées comme d'habitude (cellule sautée, ordre
  inversé, validation non sûre).

### 3.4 Le fichier BSDL

C'est un texte de quelques centaines de lignes. Ses parties :
- `entity tahx_puce`, `generic (PHYSICAL_PIN_MAP : string := "QFN64")` ;
- `port` : chaque broche avec son genre (`in`, `out`, `inout`, `buffer`, et `linkage`
  pour les alimentations) ;
- `use STD_1149_1_2001.all` ;
- **`PIN_MAP_STRING`** : broche ↔ numéro de patte du boîtier. **Cela dépend du schéma
  de câblage du QFN64**, donc de la réponse d'IHP sur la cavité ;
- `TAP_SCAN_IN / OUT / MODE / CLOCK` : TDI, TDO, TMS, TCK avec sa fréquence maximale
  (10 MHz dans le SDC) ;
- **`COMPLIANCE_PATTERNS`** : RESET (actif haut) remet le TAP à zéro, il faut donc
  déclarer qu'il doit rester à 0 pendant un test 1149.1 ;
- `INSTRUCTION_LENGTH 4`, `INSTRUCTION_OPCODE`, `INSTRUCTION_CAPTURE "0001"`. Les
  instructions `DBG_*` sont déclarées `INSTRUCTION_PRIVATE`, ce qui permet de garder
  le protocole de débogage propre à TAHX ;
- `IDCODE_REGISTER`. **Le champ fabricant de `0x1ADA8301` (bits 11..1 = 0x180) est une
  valeur provisoire, pas un code JEDEC attribué** : à choisir et à documenter. La norme
  impose le bit 0 à 1 et interdit le code `00001111111` ;
- `BOUNDARY_LENGTH 101` et `BOUNDARY_REGISTER` : pour chaque cellule, son numéro, son
  type (`BC_1`…), la broche, la fonction (`input`, `output3`, `control`,
  `observe_only`), la valeur sûre et la cellule de validation qui la commande.

Vérification : un contrôleur syntaxique et sémantique de BSDL (il en existe de libres),
puis la confrontation au RTL. Le plus simple : générer à la fois le BSDL et les vecteurs
du banc à partir de `plots.py`. Le BSDL ne touche pas au silicium : on peut le finir
après le dépôt du GDS. Il doit être prêt avant le premier test de carte.

### 3.5 Le coût, et le choix à faire

Ajouter la chaîne change la netlist du sommet : il faut **refaire tout le flux de la
puce** (placement, CTS, routage, antennes, remplissage), puis toutes les vérifications
(STA, LVS, densité, DRC minimal ≈ 3 h, antennes ≈ 4 h).
- Le GDS vérifié du 28 novembre serait abandonné.
- Rappel § 5.12 : la CTS place la racine de l'arbre des registres de façon instable.
  Un nouveau run peut tomber sur un mauvais tirage et en demander plusieurs.
- Les macros ne changent pas.

Deux voies :
- **(a) Ajouter le BSR** : conforme à 1149.1, conforme à la décision du 6 novembre, et
  utile surtout sur le premier silicium. Coût : RTL et banc (modestes), un nouveau
  dessin et ses vérifications.
- **(b) Fabriquer sans** : le GDS actuel part tel quel. Il faudrait alors :
  - rendre le TAP honnête : `EXTEST` et `SAMPLE` décodés en `BYPASS` ou documentés
    comme sans effet. Mais cela change aussi le RTL : en pratique, on garde le
    silicium tel quel et on documente ;
  - écrire un BSDL réduit qui ne déclare pas la conformité ;
  - renoncer au test des soudures et au pilotage des mémoires par JTAG.

Le débogage par `DBG_*` reste entier dans les deux cas.

### 3.6 À faire avant la fabrication

1. **Décision (Vincent) : (a) ou (b).**
2. Si (a) :
   - générateur dans `plots.py` (VHDL de la chaîne et table de l'ordre) ;
   - entité BSR dans `TAHX_SOC` et banc ;
   - suite complète des 60 tests (cycles des B_* inchangés) ;
   - `extraire_soc.sh`, puis le flux de la puce et les vérifications du § 5.14 ;
   - **budget xSPI (§ 1) sur le nouveau dessin**.
3. Dans les deux cas : le BSDL, à finir quand le brochage du boîtier est connu, et le
   choix de l'IDCODE.

---

## 4 bis. Révision du 4 décembre : nouveau dessin, contrôleur étendu, BSR

**Pourquoi.** Les fiches complètes des PSRAM ont montré qu'aucune PSRAM octale en
3,3 V n'avait le format du contrôleur. L'OctalRAM ISSI veut un second octet de commande à
00h et une adresse en ligne / colonne. L'APS12808L-3OBM a des latences de lecture
(2 LC, soit 6, 8 ou 10 cycles) et d'écriture (WLC, soit 3, 4 ou 5) qui ne se rejoignent
jamais, et le contrôleur n'en avait qu'une. Sans RTL nouveau, aucune PSRAM n'était
inscriptible en mode mémoire : pas de pile ni de tas pour TLALOC. Le dessin est donc à
refaire.

**Décisions (Vincent, 4 décembre).** Le contrôleur est étendu pour accepter les deux
PSRAM (une seconde source), et **le BSR est ajouté**, puisque le dessin est refait.
L'OctalRAM ISSI IS66WVO32M8DBLL devient la PSRAM de référence, l'APS12808L-3OBM la
seconde source. Le délai de garde reste au logiciel.

**Fait (patch 0046) :**
- **Contrôleur xSPI** : registres CFG2_CS0 / CFG2_CS1 (6 et 7), nuls au RESET, donc
  avec le comportement d'avant :
  - latence d'écriture distincte ;
  - second octet de commande constant ;
  - format d'adresse ligne / colonne ;
  - attente ajoutée par la latence variable.

  Plus le bit 29 d'IND_CMD (second octet constant en mode indirect). Les réglages de
  chaque PSRAM sont dans `vhdl_SoC/LISEZMOI.md` (§ « Formats des PSRAM »).
- **Modèle `tests/commun/PSRAM_XSPI_REELLE.vhd`**, d'après les fiches : format, latences
  comptées comme chaque fabricant, registres, DQS, octets permutés de l'OctalRAM, tCSM,
  tRWR / tCPH. **Banc `S2c_XSPI_PSRAM`** (65 vérifications) avec les deux PSRAM sur le
  même port :
  - registres ;
  - lignes écrites et relues ;
  - latence variable avec et sans rafraîchissement, latence fixe ;
  - transactions alternées entre les deux PSRAM.

  Il montre aussi qu'une ligne écrite dans l'APS sans latence d'écriture distincte est
  fausse. Quatre fautes de configuration injectées ont été vues.
- **BSR** : `SOC_BSR` (101 cellules), `TAHX_SOC` = `TAHX_SOC_NOYAU` + BSR, mêmes ports
  qu'avant. La table des cellules, le sommet et le BSDL (`pnr_InO/puce/tahx_puce.bsdl`)
  sont écrits par `plots.py --bsr --bsdl` depuis le brochage. `S13_TAHX_SOC` vérifie :
  - SAMPLE en marche ;
  - la longueur de la chaîne ;
  - PRELOAD puis EXTEST (GPIO, CS#, MEM_RESET#, UART_TX, DQ relus à travers les plots) ;
  - EXTEST après un PRELOAD nul (plus rien n'est piloté) ;
  - le retour au cœur.

  140 vérifications ; trois fautes du BSR injectées ont été vues (la troisième après un
  renforcement des contrôles).
- **Extraction** (`extraire_soc.sh`) : 4 936 cellules RTL hors macros (4 292 avant).
  En Yosys + ABC (bibliothèque typique), le sommet hors macros passe de 0,333 à
  0,358 mm². Les instances des macros deviennent `u_soc.u_noyau.u_tahx_1.*`
  (`generer_puce.py`, `hierarchie_zone.py`).

**Reste avant le dépôt** (en plus du § 4, points 1 à 3 et 7) :
1. **Nouveau dessin** : `extraire_soc.sh` (sous bash), `plots.py`, `generer_puce.py`,
   le flux complet, puis les vérifications du § 5.14 de la passation (STA, LVS, densité,
   DRC minimal, antennes) et la STA du budget xSPI (§ 1.6). Le multiplexeur du BSR est
   maintenant sur chaque chemin plot ↔ cœur.
   **Fait (7 décembre, passation § 5.18 et § 5.19)** : période portée à **31,25 ns
   (32 MHz)** ; un premier dessin avait 50 violations de hold (arbre d'horloge
   déséquilibré : fils d'horloge recoupés avant la légalisation par LibreLane),
   corrigées par l'étape `TAHX.ReparerHorloge` (0047). **Dessin à déposer :
   `RUN_2026-12-06_17-49-09`** : setup +0,61 ns au coin lent, hold +0,09 ns au coin
   rapide, 0 violation ; DRC minimal d'IHP 0, antennes d'IHP 0, densité 0, LVS propre ;
   budget xSPI passé avec SAMPLE = 1 (§ 1.6).
2. **BSDL** : le passer dans un outil BSDL (vérificateur syntaxique et sémantique), et
   reprendre le brochage du boîtier (`plots.py`, `broche()`, hypothèse de câblage direct)
   quand le schéma de câblage d'IHP sera connu. Choisir l'IDCODE.
3. **Budget xSPI** : fait avec l'OctalRAM ISSI sur le dessin à déposer (§ 1.6). Reste
   la STA de contrôle avec l'APS (remplacer la pièce dans `ports` de `memoires.json`,
   puis `sdc`, STA seule et `marges`).
4. Le démarrage en SPI 1S (§ 1.6) et, si on le souhaite, la simulation de la netlist
   finale.

## 4. Décisions du 29 novembre et ce qui reste avant la fabrication

**Décisions (Vincent, 29 novembre au soir) :**
- **Délai de garde** : laissé au logiciel (§ 2.4). Pas de RTL, pas de nouveau dessin.
- **BSR et BSDL** : reportés après le premier silicium, voie (b) du § 3.5. Le GDS vérifié
  part tel quel. La puce n'est pas conforme à 1149.1 et n'a pas de BSDL de balayage. Une
  sonde (OpenOCD) n'a besoin que de la longueur de l'IR (4 bits), de l'IDCODE et des
  codes `DBG_*`.
- **PSRAM** : sans nouveau dessin, l'OctalRAM d'ISSI ne convient pas (§ 1.7). La PSRAM
  de référence devient l'**APS12808L-3OBM** ; la flash reste l'**IS25LX512M**.

**Avant le dépôt du GDS :**
1. **Boîtier.** Il faut la réponse d'IHP sur la cavité du QFN64 pour une puce de
   7,84 × 5,00 mm, et le schéma de câblage. C'est le seul point qui pourrait remettre le
   dessin en cause (taille de la puce, ordre des plots).
2. **Exigences de dépôt d'IHP.** Confirmer quel jeu de DRC fait foi. Le DRC minimal est
   à 0 ; le DRC complet n'a pas été mené à bout (calcul de connectivité de 18 h). Confirmer
   aussi les pièces à fournir : nom de la cellule du sommet, anneau de garde, remplissage
   déjà fait. Si le DRC complet est exigé, le lancer une nuit
   (`drc_puce.sh runs/<run> --complet --mp 8`).
3. **Macros.** Vérifier que le GDS final contient les GDS réels des huit macros et pas des
   fantômes : `generer_puce.py` l'affiche, et le DRC minimal à 0 a porté sur leur
   contenu. Vérifier aussi que chaque run de macro retenu a son LVS propre : le LVS de la
   puce s'arrête à leurs broches.
4. **STA de contrôle avec l'APS12808L-3OBM** : remplacer `IS66WVO32M8BLL` par
   `APS12808L-3OBM` dans `ports` de `memoires.json`, puis `sdc`, STA seule et `marges`.
   Au port A, cela donne 20 pF sur DQ, la limite du plot 16 mA.
5. **Bancs avec les vraies mémoires** (RTL de banc seulement, pas de nouveau dessin). Le
   modèle des bancs imite une Macronix. Il faut lui ajouter le comportement de
   l'IS25LX : `03h` au démarrage, `06h` puis `81h` / `E7h`, cycles d'attente du VCR,
   commande répétée. Il faut aussi celui de l'APS : instruction d'un octet, adresse
   linéaire, latence fixe et sa façon de la compter. Puis rejouer le démarrage de
   `S13_TAHX_SOC`. Au même banc :
   - mesurer l'écart minimal de CS# haut, qui doit être ≥ 12 ns pour la flash et ≥ 18 ns
     pour l'APS : un cycle fait déjà 28,7 ns ;
   - jouer le scénario « mémoire débranchée » du § 2.4.

   Ce sont les erreurs de protocole que le budget ne voit pas.

   **Fait pour la flash (29 novembre au soir, patch 0045).** Le modèle
   `tests/commun/MEMOIRE_XSPI_OCTALE.vhd` a reçu un profil `PROFIL_G = "IS25LX"`,
   écrit d'après la fiche (tableau 8.1, § 4 et 6.5) :
   - démarrage en SPI avec une adresse sur 3 octets ;
   - registre VCR : `81h` en écriture, `85h` en lecture, 8 cycles d'attente ;
   - en octal DDR, commande sur 2 fronts dont le second octet est ignoré ;
   - `9Fh` et `05h` sans adresse, avec 8 cycles d'attente ;
   - nombre de cycles d'attente des lectures pris dans VCR[1] ;
   - DQS tiré à 0 dès la chute de CS#, et une erreur si quelqu'un d'autre le pilote.

   Nouveau banc `S2b_XSPI_IS25LX` (84 vérifications, horloge de 28,7 ns, aller-retour de
   15 ns), qui joue la séquence que suivra le logiciel de démarrage :
   - lecture `03h` en SPI ;
   - identifiant 9D 5A 1A ;
   - `06h` puis `81h` pour régler 6 cycles d'attente, puis `81h` / `E7h` pour passer en
     octal DDR ;
   - lignes lues par `FDh` et `CCh` (`CMD_INV` = 0) ;
   - effacement, attente de WIP, programmation de 32 octets relue.

   Il couvre aussi :
   - **mémoire débranchée** : lecture et écriture terminées, octets lus FFh, registre
     d'état lu FFh. Il n'y a pas de blocage, et la garde est bien au logiciel ;
   - **écart de CS# haut** : il vaut au moins **114,8 ns (4 cycles)** quand une ligne
     suit une transaction indirecte. Cela dépasse `tSHSL` de la flash (12 ns), `tCPH` de
     l'APS (18 ns), et même `tRWR` de l'OctalRAM ISSI (36 ns).

   Trois fautes injectées ont été vues : un nombre de cycles d'attente qui ne correspond
   pas, un WREN oublié et une commande inconnue. `S13_TAHX_SOC` démarre maintenant avec
   la flash IS25LX (115 vérifications, sans erreur de protocole).
   **Reste la PSRAM APS12808L-3OBM** : sa fiche en ligne ne précise pas tout ce qu'il
   faut. Il manque le front exact du début des données, la façon de compter la latence et
   le tableau des latences d'écriture. Ce dernier compte parce que le contrôleur n'a
   qu'une latence pour la lecture et l'écriture : il faut une latence d'écriture égale à
   2 × LC en latence fixe.
6. **Démarrage en SPI 1S** : son budget, à la main ou par une variante du SDC (SCLK par
   `sclk_s`, CLK / 4). Les marges devraient être plus de quatre fois plus larges.
7. *Souhaitable* : une simulation de la netlist finale (portes IHP) sur le scénario de
   démarrage. Le LVS prouve que le dessin est la netlist, pas que la netlist est le RTL.

**Après le dépôt (sans effet sur le silicium) :**
- **Carte :**
  - tampon rapide sur SCLK ;
  - tirages définis sur DQ et tirage au niveau bas sur DQS ;
  - rappels de l'I2C ;
  - `BOOT_SEL` ;
  - découplage.
- **Logiciel de démarrage :**
  - IS25LX : passage en octal, cycles d'attente ;
  - APS : MR0 en latence fixe ;
  - délais de garde dans les boucles d'attente ;
  - SAMPLE = 1 (valeur au RESET, § 1.6).
- **Configuration de la sonde JTAG** (OpenOCD) et documentation de mise en route du
  premier silicium.
- Plus tard, avec un nouveau dessin : BSR et BSDL ; format d'adresse ISSI ; `RESUME_PC_i`
  sur 32 bits (touche `ino_system`) ; correctif de la racine de l'arbre d'horloge des
  registres ; capture sur DQS. (Le 4 décembre, BSR, BSDL et format ISSI ont été faits ;
  le 6, le correctif de l'arbre d'horloge, § 4 bis.)
