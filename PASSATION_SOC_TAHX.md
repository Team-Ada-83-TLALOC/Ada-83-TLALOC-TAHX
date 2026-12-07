# Passation TAHX_SOC : puce à 31,25 ns vérifiée, BSR et xSPI étendu (7 décembre 2026)

Document pour reprendre dans une nouvelle conversation. Il remplace la passation du
16 novembre ; le soir du 18, § 5.3 (la puce : `pnr_InO/puce`) ; le 21, § 5.4 (essais de
la puce chez Vincent), § 5.5 (RWDS, latence variable des PSRAM), § 5.6 à § 5.12 (STA
de la puce routée) ; du 23 au 29, § 5.13 (vérification finale : Magic, remplissage,
DRC, antennes) et § 5.14 (puce vérifiée du 28 novembre), § 5.15 (budget d'E/S xSPI) ; le 4 décembre,
§ 5.17 (nouveau dessin : xSPI étendu, BSR) ; le 6 décembre, § 5.18 (31,25 ns, hold et
arbre d'horloge : étape `TAHX.ReparerHorloge`) ; le 7, **§ 5.19 (puce vérifiée,
`RUN_2026-12-06_17-49-09`, à déposer)**. Références :
- architecture : `ARCHI_SOC_TAHX.md` (§ 3-6 SoC, § 8 plan et STA d'assemblage) ;
- budget de timing à deux niveaux : `synth_InO/sta/assemblage/BUDGET_TIMING.md`
  (aussi `claude/BUDGET_TIMING_TAHX.md` dans le Project) ;
- procédures : `synth_InO/sta/assemblage/LISEZMOI.md`, `pnr_InO/assemblage/LISEZMOI.md`
  (§ « SDC du sommet »).

## 0. Contexte et façon de travailler

- **Projet.** TAHX_SOC : cœur in-order TAHX_1, 64 bits, en 8 macros dures, assemblées
  dans `TAHX_1` ; QFN64, mémoire xSPI octale ; IHP sg13cmos5l (5 couches : Metal1 à
  Metal4, TopMetal1), LibreLane Classic. Échanges en français avec Vincent.
- **Dépôt `Team-Ada-83-TLALOC/Ada-83-TLALOC-TAHX`.** Claude ne peut pas pousser : il
  envoie des `git format-patch` numérotés, Vincent les applique (`git apply`) et commite.
  Séries du 16-21 novembre : § 7. Ne jamais ajouter de `__pycache__/*.pyc`.
- **Environnement de Vincent.** `nix-shell` avec LibreLane 3 et OpenROAD ; numpy / scipy
  dans `~/venv_tahx` ; outils ODB par `openroad -python -exit outil.py -- args`. Locale
  française : `LC_ALL=C sort -g`. **L'extraction (`extraire_soc.sh`) se fait sous bash**
  (Yosys 0.33 + greffon GHDL), pas dans le `nix-shell` : son Yosys plus récent nomme les
  champs d'enregistrement `x[champ]` au lieu de `x.champ`, les ports ne correspondent
  plus à ceux des macros (le script le diagnostique).
- **Environnement de Claude (cloud).** Pas de LibreLane ni d'OpenROAD, mais on peut y
  installer en quelques minutes (fait le 16-17 novembre) :
  - **GHDL 4.1** (`apt-get install ghdl`) : la suite `tests_InO/lancer_tests.sh -j 2`
    (60 tests, ≈ 20 min) tourne ; `tests_InO/MESURES/BILAN.txt` suivi par git sert de
    contrôle des cycles (seule la date d'en-tête doit changer) ;
  - **Yosys 0.33 + greffon GHDL** (`apt-get install yosys yosys-plugin-ghdl`), les mêmes
    versions que chez Vincent : `pnr_InO/etat_macros.sh [--extraire M]` marche
    (`GHDL_PREFIX=/usr/lib/ghdl/mcode/vhdl`) ;
  - **OpenSTA** compilé depuis GitHub (avec CUDD, autotools contournés par
    `make ACLOCAL=: AUTOMAKE=: AUTOCONF=: AUTOHEADER=:`) et les `.lib` sg13cmos5l du PDK
    ouvert d'IHP (`git clone --sparse` de `IHP-GmbH/IHP-Open-PDK`,
    `ihp-sg13cmos5l/libs.ref/sg13cmos5l_stdcell/lib`) : STA de la liaison synthétisée
    (`tahx_1_sommet.v` + boîtes noires `src/bb/`, Yosys + ABC comme `synth_colle.sh`).
    Pas de `all_fanout` ni de `set_annotated_delay` dans cette version ; `-reference_pin`
    y plante (`Sim::isDisabledCond`). Le 21 novembre, la compilation d'OpenSTA a été
    refusée par l'environnement : pas de STA chez Claude dans cette session.

## 1. Floorplan v11h (retenu)

Positions : `canaux.PLANS["v11h"]` ; puce de l'assemblage 7079,52 × 4238,64 µm (marges
149,76 / 149,94, haut 550,2). Seules les permutations de broches le long d'un côté sont
permises. **Boîtier** : 7,08 × 4,24 mm, ≈ 7,5 × 4,6 mm avec la couronne, au-delà des
6,6 × 6,6 mm notés dans ARCHI § 1 ; Vincent a écrit à IHP (un QFN64 accepterait jusqu'à
≈ 9 mm de côté de puce selon des sources en ligne) : en attente de réponse.

## 2. État au 17 novembre : assemblage clos à 27,5 ns

Dernier assemblage (`generer_config.py v11h --lef vues --sans OpenROAD.RepairAntennas`,
`tahx_1.sdc`, 27,5 ns) : **aucune violation**.

| coin | setup | hold |
|---|---|---|
| lent (1,08 V, 125 °C) | **+0,108 ns** | +0,29 |
| typique | +7,96 | +0,17 |
| rapide | +10,11 | +0,04 |

Soit ≈ 27,4 ns au coin lent (36,5 MHz) et ≈ 19,5 ns au coin typique (51 MHz).

Runs retenus (vues dans `pnr_InO/macros/<m>/vues/`) :

| macro | run | SDC / config |
|---|---|---|
| ino_fetch | RUN_2026-11-09_16-46-17 | |
| ino_decode_predict | RUN_2026-11-09_07-59-00 | |
| ino_decode_queue | RUN_2026-11-16_00-29-22 | `_25ns_v11h_c.sdc` |
| stack_unit_16_8 | RUN_2026-11-14_05-14-00 | `_25ns_P78.sdc`, `config_v2_0514.yaml` |
| ino_data_cache | RUN_2026-11-09_16-54-59 | |
| ino_exec_arith | RUN_2026-11-12_23-08-30 | |
| **ino_exec_entier** | **RUN_2026-11-17_08-49-23** | `_25ns_v11h_c.sdc`, RTL sans reset combinatoire |
| ino_system | RUN_2026-11-10_23-40-44 | |

Étiquette git `vues_entier_1116` : vues d'entier précédentes (RUN_2026-11-16_00-32-46).
**À faire par Vincent** : commiter les vues d'entier et `config_v11h.yaml`, étiquette
`assemblage_v11h_27p5`.

Pires chemins (tous vers `stack_unit`, horloge à 4,93 ns sur stack, 4,58 sur
data_cache, 5,53 sur system) :
1. donnée chargée : data_cache `rdata[15]` (14,5 ns après l'horloge) → entier
   `complete_o.result[49]` (2,77 ns) → stack (setup 8,8 ns) : +0,108 ;
2. poignée de main : system `limits_o` (9,1 ns) → entier `mem_req_o.valid` (4,57) →
   data_cache `exec_ready_o` → entier `issue_ready_o` (2,81) → stack : +0,283 ;
3. autres bits de la donnée chargée : +0,42 à +0,77.

## 3. Ce qui a été fait et appris (16-18 novembre)

- **Reset combinatoire d'exec_entier** (9,6 ns, `reset_i → complete_o`, qui fixait la
  période) : six masquages `RESET_i = '0'` redondants retirés (L1, L3, K3 ×2, L5 ×2 ;
  sous reset, les bascules des `valid` sont remises au front et stack_unit, seul
  consommateur de COMPLETE, l'ignore). 52 tests OK, cycles inchangés. Le nouveau run
  d'entier a perdu ses 13 arcs `reset_i →` ; ses arcs critiques pour l'assemblage sont
  plus rapides (`mem_ready_i → issue_ready_o` −0,49 ns réels), son pire écart au budget
  de la macro (`issue_i.operand → mem_req_o.address`, chapelet de ≈ 45 `rebuffer`) passe
  de −3,59 à −3,84 ns **sans effet sur l'assemblage** : juger un run de macro sur ses
  arcs (`comparer_lib.py`), pas sur son `summary.rpt` contre des budgets pessimistes.
- **SDC du sommet** `pnr_InO/assemblage/tahx_1.sdc` (PNR et signoff) : période
  `CLOCK_PERIOD`, incertitude 0,5 / 0,1 ns, **sans derate** (le SDC générique d'IHP
  mettait ±5 % sur toutes les cellules, arcs des macros compris, et 0,25 ns) ; E/S
  comptées depuis une horloge virtuelle `clk_soc` de latence de source `LAT_SOMMET` =
  5,0 ns (sinon entrées 5 ns trop tôt, sorties 5 ns trop tard) ; E/S à 30 % de la
  période, `RESET_i` à 1 ns ; faux chemin `RESET_i → u_entier/complete_o*`, désormais
  sans objet (à retirer au prochain passage). STA-0450 (horloge virtuelle non propagée)
  est attendu.
- **LibreLane et les horloges propagées** : `io.tcl` cherche les chaînes
  `set_propagated_clock` / `unset_propagated_clock` **dans le texte du SDC**, même en
  commentaire ; sans elles, il propage tout ; les étapes après la CTS propagent
  `[all_clocks]`. Ne pas écrire ces mots dans `tahx_1.sdc`.
- **Arbre d'horloge du sommet** : 14 tampons (≈ 2,1 ns) entre `CLK_i` et la racine, puis
  4,6 à 5,5 ns aux macros ; l'écart system / stack (0,6 ns) coûtait tout le déficit du
  16 novembre (modèle 27,21 ns + 0,6 = 27,85 mesuré).
- **Modèle et outils** : le modèle de budget (horloge idéale) est juste à quelques
  centièmes près une fois l'écart d'horloge ajouté ; `comparer_lib.py` donne le sens des
  écarts entre deux runs, pas leur valeur (charge fixe, pire de montée et descente).
- **`extraire_units.sh`** écrivait encore dans `macros/decode_queue/` : corrigé.

Toujours valable (sessions précédentes) :
- **LibreLane est déterministe** à entrées identiques, mais très sensible : un SDC ou une
  netlist un peu différents changent les réparations, donc le placement, donc tout. Un
  budget plus large ne garantit pas un meilleur résultat (stack_unit : P78 plus serré →
  21,2 ns ; v11h plus large → 27 ns). Garder les bons runs, versionner config et SDC
  (`<m>_25ns_<version>.sdc`, `config_v2_<run>.yaml`).
- **stack_unit, chemin `decode_slot`** : le cône traverse la macro (port ouest, bascules
  à l'est) et le placement l'éparpille. `DESIGN_REPAIR_MAX_WIRE_LENGTH: 0` laisse des
  portes minuscules sur de longs fils ; 500 les coupe mais ajoute des tampons ;
  `GRT_RESIZER_HOLD_SLACK_MARGIN: 0.2` a mis 4,1 ns de hold sur le chemin critique (à
  laisser à 0,05). Remède durable : registre (§ 6).
- **Budget** (BUDGET_TIMING.md § 10) : relevé avec broches d'entrée
  (`-fields {input_pins}`), `set_max_delay` sans l'incertitude (OpenSTA la retire),
  `-min` ≤ `-max`, LAT de data_cache aux SRAM, noms de dossier = nom de module.
- **SDC des macros** : la valeur d'une entrée est un instant, celle d'une sortie le
  complément d'un instant ; les `-min` sont hérités, pas de vrais budgets de hold.
- L'OpenSTA de Vincent n'a pas `Path::arrivals()` : le relevé passe par
  `report_checks` et `texte_vers_chemins.py`.

## 4. Suite immédiate : l'alimentation du sommet (avant le SoC)

**Pourquoi maintenant.** La grille du sommet touche les macros ; le SoC, lui, n'ajoutera
que des cellules standard au sommet, alimentées par la même grille. Mieux vaut savoir
tout de suite si les huit macros doivent être refaites.

**Constat (LEF des vues).** Chaque macro a sa grille jusqu'à TopMetal1, la dernière
couche : bandes TopMetal1 horizontales de 2 µm, VPWR et VGND alternées tous les 25 µm,
arrêtées à 5,76 µm des bords ; bandes Metal4 verticales (pas 50 µm). Les broches
VPWR / VGND sont sur les deux couches. Le PDK fixe `RT_MAX_LAYER = TopMetal1` : les
macros ont pu router des signaux sur TopMetal1. Rien au-dessus pour une grille de
sommet, et les bandes ne touchent pas le bord. Par ailleurs, `generer_config.py
--avec-alim` ne fait encore que garder `IRDropReport` et les contrôles de connexion :
`OpenROAD.GeneratePDN` reste toujours sauté. Les options :

| | méthode | macros | risque |
|---|---|---|---|
| A | macros refaites en `PDN_MULTILAYER: false` (grille Metal1 + Metal4) et `RT_MAX_LAYER: Metal4` ; bandes TopMetal1 du sommet au-dessus de tout, TopVia1 sur les Metal4 des macros (`PDN_MACRO_CONNECTIONS`) | 8 relances | timing à refermer (sensibilité du flux) ; voie standard, la même grille alimente le SoC |
| B | macros gardées ; grille du sommet autour des macros, et raccords TopMetal1 sur la bande de 5,76 µm de chaque bord, jusqu'aux extrémités des bandes | aucune | script PDN sur mesure, OBS des LEF à ouvrir sur les bords ; chute de tension le long de bandes de 2 µm sur 0,7 à 2,5 mm |
| C | retirer de l'ODB final les bandes TopMetal1 des macros, refaire les vues | aucune relance de placement | chirurgie d'ODB, signaux éventuels sur TopMetal1 |

**Décision (18 novembre, après `couches_macro.py` et `bords_alim.py`) : option B.**
C est exclue (signaux sur TopMetal1 dans toutes les macros) ; `bords_alim.py` sur les
8 ODB retenus : 443 bandes TopMetal1 sur 443 atteignables par un bord, une seule
extrémité bloquée (`ino_fetch`, VGND y ≈ 869, côté droit ; l'autre bout est libre).
Les bandes vont par paires VPWR / VGND écartées de 6 µm, au pas de 50 µm, comme la
grille du PDK.

Mise en œuvre (`pnr_InO/assemblage/pdn_peigne.tcl`, `PDN_CFG`) : la grille du PDK,
puis, après `pdngen`, un **peigne** dans le halo de 10 µm de chaque côté gauche et droit
de chaque macro : deux rails Metal4 verticaux de 2,8 µm (0,5 µm du bord, écart 2 µm),
chaque bande de la macro prolongée en TopMetal1 jusqu'à son rail, chaque bande
TopMetal1 de la grille arrêtée au halo prolongée jusqu'au rail de son net, TopVia1
(3 coupures) à chaque croisement du même net. L'ordre des rails est choisi par côté ;
tout rectangle est vérifié (espacement, autre net, autres macros), un écart du même
net est comblé. `generer_config.py --avec-alim` prend par défaut `--obs peigne`
(TopMetal1 ouvert entre le bout des bandes et le bord) et écrit `PDN_CFG`.
Essai hors LibreLane : `pnr_InO/outils/essai_peigne/lancer.sh` (vraies LEF, grille
factice sur 50 phases) : 0 erreur, ≥ 21 attaches par rail, espacements et connexité
vérifiés par un script indépendant. **Validé le 18 novembre** (RUN_2026-11-18_17-26-38, `--avec-alim`, 27,5 ns) : 16 côtés
peignés, 0 erreur, 5 229 coupures TopVia1EWNS, au moins 20 attaches par rail ;
`check_power_grid` sans erreur, « All shapes connected » sur VPWR et VGND ; routage
détaillé 0 DRC ; setup lent +0,118 ns. Avertissements sans effet : PDN-0110 (vias
Metal4 → TopMetal1 refusés **dans** les macros par l'OBS, grille de macro par défaut de
LibreLane) et PDN-0195 (vias de rails Metal1 au bord des halos). Restent :
- hold lent −14 ps sur `ICACHE_INVALIDATE_i → u_fetch` : entrée comptée depuis
  `clk_soc` (5,0 ns) alors que l'horloge arrive à 5,64 ns sur fetch, hold de bibliothèque
  de la macro 1,72 ns ; artefact du budget d'E/S, à régler avec `LAT_SOMMET` et
  l'équilibrage de l'arbre (§ 4, plus bas), ou au niveau `TAHX_SOC` ;
- chute de tension : 2,8 mV mesurés, mais `power__total` = 1,8 mW, la puissance des
  macros n'étant pas dans leurs `.lib` ; à refaire avec la puissance de chaque macro
  (estimation à la main : < 1 mV dans les peignes et les bandes pour 10 mA par macro) ;
- 8 réseaux en violation d'antenne (RepairAntennas sauté, GRT-0183) ; DRC KLayout /
  Magic et LVS sur les GDS réels à confirmer.

Premiers pas proposés (avant la décision, pour mémoire) :
1. Mesurer sur l'ODB de chaque macro l'usage de TopMetal1 par les signaux (petit outil
   ODB à écrire) : décide entre A et C, et du `RT_MAX_LAYER` des futures relances.
2. Essai de A sur une petite macro (`ino_decode_queue` ou `ino_system`) : timing comparé
   par `comparer_lib.py` ; et essai d'une grille de sommet (implémenter réellement
   `--avec-alim` : `GeneratePDN`, `PDN_MACRO_CONNECTIONS`, `FP_PDN_*`), puis
   `IRDropReport`.
3. Si A, grouper les relances avec les autres raisons de refaire une macro (option 2,
   § 6 ; `RESUME_PC_i` si `ino_system` est touchée).

Aussi au sommet : équilibrer l'arbre d'horloge selon les latences internes des macros
(`latences_slow.txt`), puis ajuster `LAT_SOMMET` ; antennes (`--sans
OpenROAD.RepairAntennas`, GRT-0183) à reprendre avec la grille.

## 5. SoC complet (en parallèle, côté RTL)

Objectif (Vincent, 18 novembre) : **deux interfaces Octal SPI (xSPI), une I2C préparée
pour une future I3C, une UART**, plus le débogage, le temporisateur et les registres
système. Décisions dans ARCHI § 3-6 ; ordre retenu (ARCHI § 9, étape 2) :
1. matrice 2 × 2 (D > I, + maître de débogage), agrégation de 4 mots de 64 bits en une
   ligne de 32 octets, **un** contrôleur xSPI (`xspi_controller` + `xspi_phy`, délai de
   garde), modèles VHDL de PSRAM puis de flash octales (démarrage `0x03` sur 3 octets) ;
2. attributs mémoire et port `R_*` (`exec_mem_req` → `TO_PA_EXEC` → `INO_DATA_CACHE`,
   faute 132 dans `VALID_ACCESS`), bus de registres, `BOOT_SEL`, `NULL_GUARD` ;
3. second port xSPI, `MEM_RESET#`, mode indirect ;
4. UART, I2C, temporisateur, registres système ; TAP JTAG, débogage, BSR, BSDL ;
5. sommet `TAHX_SOC` ; `RESUME_PC_i` réduit à 32 bits.

**I2C prête pour I3C** : plots bidirectionnels capables de push-pull et de drain ouvert
(drain ouvert par la validation de sortie), tirage au niveau haut commandable (I3C
demande une résistance de rappel pilotée par le contrôleur), SCL en push-pull possible ;
machine I2C séparée de la couche de bits pour ajouter plus tard le mode SDR d'I3C
(12,5 MHz). À reporter dans ARCHI au moment du RTL.

Fait au 18 novembre (`vhdl_SoC/LISEZMOI.md`, patchs 0002-0010 sur `2f4ed39`) : **toutes
les pièces du SoC existent et sont reliées dans `TAHX_SOC`** (`vhdl_SoC/S13_TAHX_SOC.vhd`),
sauf les cellules BSR (avec la liste des plots) et le délai de garde xSPI.
- Matrice (`S1_SOC_MATRICE`, 60 vérifications) ; port xSPI, SCLK = CLK / 2 décidé par
  Vincent, mode indirect (`S2_XSPI`, 136) : ligne de 32 octets en 1 156 cycles en SPI 1S
  (démarrage), 60 en octal DTR ; ≈ 6 530 cellules, 789 bascules avec le mode indirect.
- UART (`S5_UART`, 51), I2C prête pour I3C (`S7_I2C`, 48), TAP JTAG et module de
  débogage (`S9_DEBUG`, 25) ; patch 0009.
- Patch 0010 : attributs mémoire `INO_ATTRIBUTS` dans `TAHX_1` (`M4_INO_ATTRIBUTS`, 156) ;
  décodeur `R_*` `SOC_REGISTRES`, temporisateur, registres système avec démarrage
  (`MEM_RESET#`, `BOOT_SEL`, `CORE_HOLD`) (`S10_REGISTRES`, 172) ; sommet `TAHX_SOC` et banc
  d'intégration `S13_TAHX_SOC` (103 : la puce vue de ses plots, une flash sur CS0 du port
  A, pilotée par JTAG : CORE_RESET + HALT_ON_RESET, registres, flash par le cache, fautes
  d'attributs, UART, GPIO, IRQ). Suite complète : 60 bancs OK, cycles des B_*
  inchangés (`BILAN.txt`).
- Chaque banc est éprouvé par des fautes injectées : les survivantes ont mené à des
  vérifications de plus (ou étaient équivalentes, notées).
- Décision de câblage : le débogueur atteint la mémoire par le port EXEC du cache de
  données (ARCHI § 6, § 5.1 révisé), pas par la matrice.

### 5.1 Comment tout est relié (`TAHX_SOC`)

```
TAHX_1 ── I_*, D_* ──> SOC_MATRICE ──> XSPI_PORT A (BOOT_G) ── plots xSPI A, MEM_RESET_A#
  │                              └───> XSPI_PORT B          ── plots xSPI B, MEM_RESET_B#
  │ (INO_ATTRIBUTS, entre EXEC et le cache de données)
  ├── R_* ──> SOC_REGISTRES ── SEL(0..5) ──> SYSTEME, TEMPORISATEUR, UART, I2C, xSPI A, B
  └── DBG_* <── DEBUG_MODULE <── CTL, ADR, WDATA, bascule ── JTAG_TAP ── TCK TMS TDI TDO
```
- Retours vers le cœur : `CS_TYPE` / `CS_SIZE` des deux ports xSPI → attributs ;
  `BOOT_SEL`, `NULL_GUARD`, `ICACHE_INVALIDATE`, `IRQ_PENDING` (après IRQ_MASQUE) depuis
  `SYSTEME` ; `HALT_REQ`, `RESUME_REQ`, `RESUME_PC` depuis le débogueur.
- RESET : `RESET_i` resynchronisé ; `rst_sys` = RESET ou `CORE_RESET` (tout sauf TAP et
  module de débogage) ; cœur = `rst_sys` ou `CORE_HOLD` (impulsion `MEM_RESET#` et reprise
  des mémoires). `BOOT_BLOCK` = 0 ou `0x1000_0000` selon BOOT_SEL.
- IRQ : 0, 1 temporisateur, 2 UART, 3 I2C, 4 GPIO.
- Plots : triplets (sortie, validation, entrée), xSPI en haute impédance pendant `rst_sys`.

### 5.2 Conséquences pour l'assemblage (à faire chez Vincent)

1. **L'entité `TAHX_1` a changé** (ports à la fin, tous avec valeur par défaut) :
   `ATTR_EN_i`, `CS_TYPE_i`, `CS_SIZE_i`, `BOOT_SEL_i`, `NULL_GUARD_i`, le port `R_*` et le
   port `DBG_*`. Aucune macro ne change : `INO_ATTRIBUTS` est de la logique de liaison
   (823 cellules génériques), entre `exec_mem_req` et le port EXEC d'`ino_data_cache`.
   Il faut ré-extraire la colle du sommet (`extraire_sommet.sh`) ; tant que le sommet
   reste `TAHX_1` avec `ATTR_EN_i = 0`, le décodage se simplifie à la synthèse (seul
   restent les multiplexeurs du débogueur, à 0).
2. **Le sommet d'assemblage devient `TAHX_SOC`** : nouvelles broches (44 signaux de
   l'ARCHI § 7, en triplets), blocs SoC en cellules standard (ordre de grandeur Yosys
   générique : 2 × 6 530 xSPI, matrice, 1 600 I2C, 1 000 UART, 2 100 temporisateur,
   1 000 système, 860 décodeur, 1 350 débogage, 820 attributs ≈ 30 000 cellules),
   placement sud-ouest / sud-est (ARCHI § 8), domaine TCK à déclarer au SDC.
3. **Chemin à surveiller** : `READY` du cache de données dépend combinatoirement de la
   validité de la requête ; elle passe maintenant par le décodage de `0xF00` des
   attributs. Le tour EXEC → attributs → cache → `READY` → attributs → EXEC est à mesurer
   à la STA (budget FAST_PIPE) ; si besoin, précalculer `vers_r` dans `ino_execute`.

Le RTL et ses bancs peuvent avancer chez Claude (GHDL, Yosys pour les surfaces) pendant
que Vincent fait les essais d'alimentation. Bancs unitaires, puis modèles de mémoire
octale dans N3 et mesure des cycles sur les B_*. Placement : bloc SoC sud-ouest
(matrice, xSPI) et bloc sud-est (UART, I2C, registres, débogage) d'ARCHI § 8, à revoir
avec la taille de cavité.

Points 1 et 2 repris par la puce (§ 5.3) : le sommet n'est plus `TAHX_1` mais
`tahx_puce`, et `extraire_soc.sh` remplace la ré-extraction de `TAHX_1`.

### 5.3 La puce : `pnr_InO/puce` (18 novembre, soir ; `pnr_InO/puce/LISEZMOI.md`)

Sur l'étiquette `RTL_SoC_complet` (commit `43bef65`). Flux **Chip** de LibreLane 3
(couronne de plots, anneau de garde, remplissage, densité), d'après le gabarit de puce
d'IHP pour sg13cmos5l.

```
pnr_InO/puce/extraire_soc.sh        # src/tahx_soc_sommet.v (TAHX_SOC hors macros)
pnr_InO/puce/plots.py               # src/tahx_puce.v (64 plots autour de TAHX_SOC)
pnr_InO/puce/generer_puce.py        # config_puce_v11h.yaml
cd pnr_InO/puce && librelane config_puce_v11h.yaml
```

- **Extraction** : boîtes noires des 8 macros identiques à celles de l'assemblage
  (ports inchangés : mêmes vues, GDS, `.lib`) ; 4 182 cellules RTL hors macros.
  Surface (Yosys + ABC, coin lent) : ≈ 21 800 cellules, 0,33 mm², dont 0,165 mm² pour
  les deux contrôleurs xSPI, 0,033 temporisateur, 0,028 I2C, 0,022 TAP, 0,022 UART.
  La place libre du cœur (≈ 15 mm²) suffit largement ; placement global libre.
- **Plots** (`plots.py`, seule source du brochage) : 16 par côté, xSPI A à l'ouest,
  xSPI B au sud, UART / I2C / JTAG / GPIO4-7 à l'est, CLK, RESET, GPIO0-3 au nord ;
  5 VDD, 5 VSS, 5 IOVDD, 5 IOVSS ; 16 mA pour xSPI, 30 mA pour I2C, 4 mA ailleurs.
  `I2C_RAPPEL_o` sans plot (pas de rappel commandable dans les plots d'IHP).
- **Géométrie** : cœur = puce de l'assemblage (7 079,52 × 4 238,64) décalé de
  (380,16 ; 380,10) ; **puce 7 840 × 4 999 µm (7,84 × 5,00 mm)**, à confronter à la
  réponse d'IHP sur la cavité du QFN64 (§ 1). Les marges de 150 µm et le haut de 550 µm
  de l'assemblage (`--marge`, `--marge-haut`) pourraient se réduire.
- **Alimentation** : nets VDD / VSS, IOVDD / IOVSS ; grille du PDK, anneau du cœur
  (2 × 15 µm) relié aux plots, peignes de `pdn_peigne.tcl` (macros VPWR / VGND sur
  VDD / VSS par `PDN_MACRO_CONNECTIONS`, instances `u_soc.u_tahx_1.*`).
- **SDC** `tahx_puce.sdc` : `clk` sur `p_clk/p2c`, `tck` (100 ns) asynchrone, E/S xSPI
  à 30 % depuis `clk_ext` (latence 5 ns), charge 5 pF, entrées asynchrones en faux
  chemins, JTAG depuis `tck`.
- **Contrôles** : synthèse Yosys de `tahx_puce` avec les `.lib` des cellules et des plots
  (64 plots gardés, `check -assert` propre, noms d'instance des macros conformes). Pas
  de LibreLane ni de STA chez Claude (compilation d'OpenSTA refusée dans cette session).
- **Premier essai à lancer chez Vincent** : LVS, DRC Magic / KLayout, antennes et
  `RepairAntennas` sautés (`--verif` les garde). À lire : `PadRing`, lignes `[PEIGNE]`
  et `check_power_grid`, STA après routage (le tour EXEC → attributs → cache → READY,
  § 5.2 point 3), `SealRing`, `Density`.

### 5.4 Essais de la puce chez Vincent (19-21 novembre)

Chaque blocage, sa cause et son remède (patchs 0004-0011, § 7) :

| étape | symptôme | cause | remède |
|---|---|---|---|
| extraction | 8 macros « DIFFÉRENTE » | texte des boîtes noires comparé, différent selon l'installation | comparaison des ports (nom, sens, largeur) (0004) ; sous bash, pas `nix-shell` (0006, § 0) |
| GeneratePDN | 16 rails du peigne sans attache | `pdngen` arrête une bande TopMetal1 à son dernier via Metal4, pas au halo ; le décalage du cœur a changé la phase de la grille | fenêtre `PEIGNE_PORTEE_GRILLE` = pas de la grille + 5 µm, une attache par bande (0005) |
| GeneratePDN | 2 erreurs restantes, canal de 80 µm decode_predict \| decode_queue | VDD n'y a qu'un via : `pdngen` retire le bout de bande | rail sans attache d'un côté = avertissement si l'autre côté en a (0007) |
| routage global | débordement 25 742, puis 6 943 | périphériques du SoC entassés à la jonction ; puis 204 nets sur 401 de la zone = branche du bus d'issue stack → entier vers arith | obstructions molles (0008) ; `hierarchie_zone.py --nets` ; **arith descendue de 120 µm** (`--decale`, 0009) : **débordement 0** |
| routage détaillé | 0 violation en ≈ 40 min, puis 35 h de boucle d'antennes (1 317 diodes) et 4 à 9 violations au nord d'entier | `DRT_ANTENNA_REPAIR_ITERS` = 3 : réparation puis routage complet à chaque tour | `--drt-antennes N`, `--diodes` (0010) ; essai en cours avec `--drt-antennes 0` |
| contrôles | « 2 critical disconnected pins » | `p2c` des plots DQS sans charge (instance critique si aucune sortie reliée) | fil gardé (0011), remplacé par la vraie entrée RWDS (0012, § 5.5) |

Commande de la puce au 21 novembre :
```
./extraire_soc.sh            # sous bash
python3 plots.py
python3 generer_puce.py --decale ino_exec_arith=0,-120 \
   --molle 3730,1609,5231,1897 --molle 5055,1897,5231,2369 --drt-antennes 0 \
   --marge-hold 0.15                                   # depuis 0014
librelane config_puce_v11h.yaml
```

À retenir :
- le canal data_cache | arith porte la branche des bus `issue_a/b/c` vers arith en plus
  du trafic du SoC : voir les nets par blocs (`hierarchie_zone.py --nets`, qui traverse
  les tampons) avant de jouer sur la densité ;
- après 0 violation au premier routage, la boucle d'antennes peut coûter des dizaines
  d'heures : régler les antennes à part (`--avec-antennes --drt-antennes 1` ou
  `--diodes`), une fois le reste propre ;
- RSZ-0062 / RSZ-0064 (réparations de timing incomplètes) : à juger sur la STA après
  routage ; GRT-0183 : relever la ligne du journal s'il revient.

### 5.5 RWDS en entrée : latence variable des PSRAM (21 novembre, patch 0012)

Avant fabrication, pour ne pas restreindre les mémoires branchables sur les ports xSPI
(PSRAM octales HyperBus / xSPI à latence variable, mise en route du silicium) :
1. **entrée DQS** : `XA_DQS_i`, `XB_DQS_i` de `TAHX_SOC`, sur le `p2c` des plots DQS
   bidirectionnels ;
2. **RWDS échantillonné par le PHY** comme un neuvième bit de DQ (mêmes bascules, même
   instant SAMPLE 0/1/2) ; sonde au dernier octet d'adresse, valeur trois cycles plus
   tard, pendant l'attente ;
3. **latence variable** : `LAT_VAR` (CFG bit 7, IND_CMD bit 28) ; RWDS = 1 pendant la
   commande double l'attente, en lecture et en écriture ; LATENCE ≥ 2 exigée ;
4. **état** : ETAT bit 3 = RWDS lu à la dernière commande (même sans LAT_VAR), bit 4 =
   niveau de RWDS resynchronisé.

Coût : ≈ 110 cellules (4 292 cellules RTL hors macros, contre 4 182). Bancs :
`S2_XSPI` scénario 10 (163 vérifications ; modèle `MEMOIRE_XSPI_OCTALE` avec RWDS
bidirectionnel, `RWDS_CA_G`, `LAT_FIXE_G`, `COLLISION_i`), `S13_TAHX_SOC` (115, ports A
et B variés séparément) ; 8 fautes injectées, toutes vues ; suite complète 60 tests OK,
cycles des B_* inchangés. **Carte** : tirage au niveau bas sur DQS (une flash ne le
pilote pas). Non fait : capture des données sur DQS (seulement utile à SCLK = CLK).

### 5.6 Première STA de la puce routée (21 novembre, patch 0014)

RUN_2026-11-21_15-06-00 (avant 0012, `--drt-antennes 0`, ≈ 1 h jusqu'à `STAPostPNR`) :

| coin | setup | hold |
|---|---|---|
| lent | **−8,29 ns**, TNS −57,8, 78 violations (76 entre bascules) | −0,10 (1) |
| typique | +1,82 | −0,13 (7) |
| rapide | +1,22 | −1,16, TNS −8,4, 36 (22 vers des sorties) |

plus 82 max slew (coin lent) et 4 max cap.

- **Setup** : un seul mécanisme. Pire chemin (`cellules_chemin.py`) : system
  `disp_sel_o` (6,95 ns) → stack → system `disp_i` → `mem_req_o.address[29]` à
  22,2 ns → décodage `0xF00` d'`INO_ATTRIBUTS` → validité du cache → `exec_ready_o` →
  `mem_ready_i` d'entier → `issue_ready_o` → stack (setup de bibliothèque 7,2 ns).
  `ATTR_EN_i` = 1 dans la puce rend READY dépendant de l'adresse (§ 5.2 point 3,
  prévu). Mêmes causes : decode_queue −4,61, cache −2,45 / −2,12 (validité, setup
  5,74 ns), entier −1,86, ≈ 60 bascules du port `R_*` de `SOC_REGISTRES` (−0,4 à
  −1,2, validation par `R_REQ`). Reste à part : donnée chargée cache → stack −0,76 à
  −0,39 (+0,108 dans l'assemblage : deux multiplexeurs de réponse en plus et
  l'horloge de system 0,68 ns après celle de stack).
- **Correction (0014)** : ni la validité vue par le cache ni READY ne dépendent plus de
  l'adresse (requêtes vers `R_*` présentées aussi au cache avec `outside` = 1, réponse
  ignorée ; READY = cache et `R_*` ; détail : `vhdl_SoC/LISEZMOI.md`) ; `rdata` sans
  masque (un multiplexeur de moins) ; `SOC_REGISTRES` prend adresse et donnée à chaque
  cycle de repos. Vérifié par cône bit à bit sur la netlist extraite (l'adresse
  atteignait la validité et `mem_ready` avant, plus maintenant) ; `M4_INO_ATTRIBUTS`
  165 vérifications, fautes injectées vues ; suite complète 60 tests OK, cycles des
  B_* inchangés. Pas de STA chez Claude : le gain se lit au prochain run.
- **Hold** : sorties lentes (GPIO, MEM_RESET#, −0,4 à −1,16) et sorties xSPI (−0,05 à
  −0,22) au coin rapide, comptées depuis `clk_ext` (5 ns) : sans objet → faux chemins
  de maintien dans `tahx_puce.sdc` ; SCLK (setup −0,98 / −0,43 : bascule du front
  descendant, demi-période) en faux chemin, la vraie contrainte étant DQ / CS# contre
  SCLK (budget d'E/S). Petites violations entre bascules du SoC (−0,12 au plus) :
  `generer_puce.py --marge-hold 0.15` (`GRT_RESIZER_HOLD_SLACK_MARGIN`).
- À regarder au prochain run : la donnée chargée et l'écart d'horloge system / stack
  (l'arbre de la puce : 14 tampons jusqu'aux macros, system 3,74 ns, stack 3,06 ns au
  coin lent) ; les 82 max slew et 4 max cap (`checks.rpt`).

### 5.7 Deuxième STA (21 novembre au soir, avec 0014 ; patch 0015)

| coin | setup | hold |
|---|---|---|
| lent | **−3,90 ns**, TNS −5,9, 5 violations | −0,77 (23) |
| typique | +2,56 | −1,13 (45) |
| rapide | +1,81 | **−1,28**, TNS −17,2, 82 |

197 max slew (lent), 243 max fanout (feuilles d'horloge, 9 à 15 pour 8), 5 max cap.

- **Setup.** READY ne dépend plus de l'adresse (le −8,29 a disparu). Pire chemin :
  adresse d'`ino_system` à 23,7 ns → décodage d'`outside` (13 étages, deux portes
  `nand3_1` / `o21ai_1` à 1,3 ns chacune, transitions de 1,4 à 1,7 ns ; 5,4 ns de fils
  vers les registres de configuration des ports xSPI) → `outside` du cache (setup
  1,39 ns) : −3,90. Puis system → stack −0,89, une bascule du SoC → stack −0,83
  (chemins à lire), donnée chargée cache → stack −0,15 / −0,13.
- **Correction d'`outside` (0015)** : configuration mise en masques dans des bascules
  d'`INO_ATTRIBUTS` (153), un cycle plus tard ; par requête, ET / OU avec les masques,
  quatre fenêtres en parallèle ; profondeur 11 au lieu de 18 (portes génériques) ;
  équivalence vérifiée par banc aléatoire (≈ 392 000 cycles) ; détail :
  `vhdl_SoC/LISEZMOI.md`.
- **Hold et slew : les réparations après le routage global ne tournaient pas.** Dans
  LibreLane, `RUN_POST_GRT_DESIGN_REPAIR` et `RUN_POST_GRT_RESIZER_TIMING` sont faux
  par défaut ; les configurations des macros les mettent à vrai, pas celles de
  l'assemblage ni de la puce : `GRT_DESIGN_REPAIR_*` et `--marge-hold` restaient sans
  effet, le hold n'était réparé qu'après la CTS, sur des fils estimés. `generer_puce.py`
  les active désormais (`--sans-reparations-grt` pour revenir en arrière).
- **Horloge** : l'arbre des registres du SoC (`clkbuf_regs_*`, ≈ 25 niveaux sur toute
  la puce) arrive à ≈ 7,6 ns au coin lent, celui des macros entre 2,9 et 4,1 ns
  (system 1,2 ns après data_cache). La CTS équilibre les registres sur les bascules
  internes des macros (`max_clock_tree_path` de leurs `.lib` : 0,7 à 2,8 ns) et
  n'insère que 4 `delaybuf` côté macros : les registres restent 3 ns et plus en
  retard. D'où le hold macro → bascule du SoC (−1,28) et le setup bascule → stack
  (−0,83). Leviers possibles : `CTS_DELAY_BUFFER_DERATE_PCT`, réparations du hold
  après routage global (ci-dessus).
- Max slew : 12 sorties lentes à 4 mA sous 5 pF (7,7 ns pour 3,5 de limite de
  caractérisation des plots) et des nets internes jusqu'à 5,6 ns (réparation après
  routage global absente, ci-dessus).

### 5.8 Troisième STA (21 novembre, avec 0015 ; patch 0016)

| coin | setup | hold |
|---|---|---|
| lent | **−1,87 ns**, TNS −2,48, 8 violations | +0,43 |
| typique | +2,01 | +0,23 |
| rapide | +1,73 | +0,09 |

Hold propre, max cap 0, max slew 17 (197 avant). Pire chemin : à lire.
- Chemin 2 (−0,26) : le tour de READY de l'assemblage (+0,283 alors) : system
  `limits_o` (9,17 ns) → entier `mem_req_o.valid` (4,17) → validité du cache →
  `exec_ready_o` → READY → entier `issue_ready_o` (2,62) → stack (setup 7,2) ;
  horloge de system 0,68 ns après celle de stack.
- Chemin 3 (−0,14) : system → READY du cache → **≈ 16 cellules de retard de hold
  (`dlygate4sd3`, ≈ 0,6 ns chacune au coin lent)** → bascule du SoC. La réparation du
  hold (au coin rapide) compense l'arbre des registres, en retard sur les macros, et
  coûte ≈ 10 ns au coin lent.
- **Arbre d'horloge** : registres à ≈ 8,4 ns au coin lent (≈ 4,9 au rapide), macros
  à 3,3 – 4 ns. Entre le dernier tampon `wire*` du tronc et `clkbuf_regs_0_clk`, un net
  de 0,75 pF sans tampon : 1,3 ns et 2,5 ns de transition. Outil
  `pnr_InO/outils/arbre_horloge.py` (positions, étages, longueurs, nets longs de
  l'arbre) pour comprendre ; `generer_puce.py --var CLE=VALEUR` pour essayer des
  réglages de CTS (`CTS_DELAY_BUFFER_DERATE_PCT`, `CTS_CLK_MAX_WIRE_LENGTH`…).

**Pire chemin (−1,87) et cause de l'écart d'horloge.** stack `commit_o.slot` →
bascules de `u_frontend_control` (`committed_ghist_s`, `committed_ras_s`, logique de
liaison de `TAHX_1`) : 85 étages, dont **46 cellules de retard de hold (29,7 ns au
coin lent)**, 7 de logique. Les autres violations : même famille (stack →
`_3634x_`), le tour de READY (−0,26), system → bascule du SoC (−0,14), et des écarts
de quelques centièmes. Journal de la CTS : la CTS équilibre (arbre des registres de
17 – 18 tampons, macros 6 + 4 `delaybuf`), **puis** `repair_clock_nets` coupe les
fils d'horloge longs tous les `CTS_CLK_MAX_WIRE_LENGTH` = 300 µm : « Inserted 318
buffers in 124 nets », presque tous dans l'arbre des registres qui couvre la puce
(un tampon `wire*` entre chaque niveau `clkbuf_*`), avec l'avertissement RSZ-0065
(longueur optimale ≈ 2 278 µm : en deçà, le retard des fils augmente). L'équilibre
est perdu après coup (registres ≈ 3 ns en retard), et la réparation du hold paie
l'écart sur tous les chemins macro → registre. Les 300 µm venaient de la
configuration d'assemblage, où l'arbre était petit. Essai :
`generer_puce.py ... --var CTS_CLK_MAX_WIRE_LENGTH=2000`.

### 5.9 Quatrième STA (22 novembre, `CTS_CLK_MAX_WIRE_LENGTH` = 2000 ; patch 0018)

| coin | setup | hold |
|---|---|---|
| lent | **−0,91 ns**, TNS −3,60, 22 violations | +0,38 |
| typique | +0,81 | +0,24 |
| rapide | +0,78 | +0,12 |

Max cap 0, max slew 20. `repair_clock_nets` : 13 tampons dans 7 nets (318 dans 124
avant).
- 19 des 22 violations, dont les trois pires (−0,91, −0,78, −0,43) : system →
  entier → READY du cache → **`dm_rdata`** (64 bascules du module de débogage), avec
  encore 17 cellules de retard de hold (10,5 ns). Cône bit à bit sur la netlist
  extraite : `exec_ready_o` du cache atteint 143 bascules, dont 128 entrées de
  `dm_rdata` (donnée et validation). Cause : `DEBUG_MODULE` prenait la réponse sur
  `M_RVALID and (attente or M_READY)`, pour une réponse dans le cycle même de
  l'acceptation, impossible par `INO_ATTRIBUTS` (réponse au plus tôt au cycle
  suivant). **0018 : `M_RVALID and attente`** ; bancs S9 et S13 inchangés, suite
  complète 60 tests OK ; `exec_ready_o` n'atteint plus que 10 bascules (états
  d'`INO_ATTRIBUTS`, de `SOC_REGISTRES` et du débogueur). `generer_puce.py` écrit
  désormais `CTS_CLK_MAX_WIRE_LENGTH: 2000`.
- Restent : stack `commit_o.slot` → `u_frontend_control` −0,18 (cellules de hold),
  cache → stack −0,09 (donnée chargée), system → stack −0,05 (tour de READY).
- `arbre_horloge.py` ne sortait rien après la racine (exception sur la sortie
  d'erreur) : 0018 écrit la trace sur la sortie standard, ligne à ligne.

### 5.10 Cinquième STA (22 novembre, avec 0018 ; patch 0019)

| coin | setup | hold |
|---|---|---|
| lent | **−0,19 ns**, TNS −0,36, 3 violations | −0,05 (1) |
| typique | +0,40 | −0,36 (4) |
| rapide | +0,45 | **−0,52**, TNS −2,06, 8 |

Max cap 1, max slew 24. `repair_clock_nets` : 10 tampons dans 6 nets.
- **Setup** : les 3 violations sont la donnée chargée, cache `exec_rsp_o.rdata`
  (16 ns après l'horloge) → multiplexeur de réponse d'`INO_ATTRIBUTS` (`mux2_1`,
  0,44 ns) → entier `mem_rsp_i` → `complete_o` (2,9 – 3,1 ns) → multiplexeur
  `complete_s` du cœur → stack (setup 6,2 – 6,7 ns) : −0,19, −0,13, −0,05.
  **0019** : `rdata` de la réponse par OU au lieu du multiplexeur. La donnée du cache
  est nulle hors réponse (`NO_MEM_RESPONSE`) et pour une faute (`result` remis à 0 à
  l'acceptation ; une requête vers `R_*` est une faute `outside`) ; celle de `R_*` est
  masquée par `R_RVALID` dans `INO_ATTRIBUTS` (`SOC_REGISTRES` garde la dernière
  lecture). Faute injectée (masque retiré) : vue par S13.
- **Hold** : entre bascules du SoC (compteur du temporisateur, et `_3685x_` →
  `_362xx_`), par écart d'horloge local : un net de feuille de l'arbre des registres
  (`clknet_6_44__leaf_s_clk_i_regs`, 0,72 pF, 1,5 ns de transition au coin rapide,
  0,76 ns de fil) arrive tard sur `clkbuf_leaf_189`. Avec 2 000 µm, `repair_clock_nets`
  ne coupe plus certains nets de feuille longs. Essai : `--var
  CTS_CLK_MAX_WIRE_LENGTH=1000` (entre 300, qui retardait les registres de 3 ns, et
  2 000).
- `arbre_horloge.py` : `dbNet` n'a pas `getId` en Python ; 0019 identifie nets et
  broches par leurs noms.

### 5.11 Sixième STA (22 novembre, 0019 et `CTS_CLK_MAX_WIRE_LENGTH` = 1000 ; patch 0020)

| coin | setup (pire / entre bascules) | hold |
|---|---|---|
| lent | **−0,61 ns**, TNS −1,17, 4 violations | +0,42 |
| typique | +1,00 / +8,47 | +0,23 |
| rapide | +0,83 / +10,16 | +0,12 |

Max cap 0, max slew 16. CTS : 12 `delaybuf` vers les macros (3 – 4 avant),
`repair_clock_nets` 50 tampons dans 22 nets. **Hold propre** : 1000 µm devient la
valeur par défaut de `generer_puce.py` (0020).
- Setup : tour de READY system → entier → cache → entier → stack −0,61 (dont une
  cellule de hold de 0,77 ns) ; donnée chargée cache → OU d'`INO_ATTRIBUTS`
  (`a21oi` + tampon + `inv`, ≈ 0,6 ns) → entier → stack −0,43 (setup de stack
  8,8 ns sur `complete_i.result[49]`), −0,08, −0,05. Horloges : cache 2,58 ns,
  stack 2,63 ns au coin lent.
- **Fréquence** : la même puce passe le setup au coin lent à ≈ 28,2 ns (35,5 MHz) ;
  coin typique entre bascules +8,5 ns (≈ 19 ns, 52 MHz). Les pires chemins des
  coins typique et rapide sont des entrées xSPI vers les bascules du front
  descendant (budget d'E/S à écrire).
- `arbre_horloge.py` (premier passage réel) : macros à 19 – 21 étages, registres 22 –
  26 (longueur médiane 10 mm, 13 mm au plus) ; les premiers niveaux de l'arbre des
  registres vont et viennent entre x ≈ 2 770 et 3 890 µm (1,1 mm par segment) :
  tampons de la CTS légalisés de part et d'autre d'une macro. Piste si l'on veut
  raccourcir l'arbre : `CTS_DISTANCE_BETWEEN_BUFFERS` plus grand.

### 5.12 Septième STA (22 novembre, `--periode 28 --verif`) : un mauvais tirage

Même configuration que § 5.11 sauf la période : setup **−17,9 ns** au coin lent, 832
violations (793 entre bascules), hold propre. Chemins : sorties du cache (`d_wdata_o`,
port D_ vers la matrice) → jusqu'à **58 cellules de hold (37,8 ns)** → bascules du SoC.
- `arbre_horloge.py` sur l'ODB de la CTS : `clkbuf_regs_0_clk`, racine de l'arbre des
  registres, est placé **par la CTS** en (3 884 ; 1 885), au sud, au lieu de la racine
  du H (3 902 ; 2 973) comme au § 5.11 : deux nets de tronc sans tampon (1 556 et
  1 110 µm, 0,6 pF chacun, 1,6 – 1,85 ns de transition), registres à ≈ 3,9 ns au coin
  rapide (1,6 ns au § 5.11). Ce n'est pas un déplacement ultérieur (même position
  après `ResizerTimingPostGRT`).
- Journaux : après la CTS, 225 extrémités en violation de hold, 254 cellules de hold ;
  après le routage global, **2 103 extrémités en violation**, « Unable to repair all
  hold checks », 45 cellules. Les chaînes se concentrent sur quelques nets partagés
  (≈ 60 cellules sur un même chemin), dimensionnées sur des latences d'horloge
  estimées avant routage et bien plus grandes que celles du routage final.
- `d_wdata_o` du cache sort 4,3 ns au plus tôt après l'horloge au coin rapide : ce
  chemin n'a pas besoin de cellules de hold avec l'arbre final ; il les a reçues pour
  les latences estimées.
- **Conclusion** : la CTS de LibreLane place la racine de l'arbre des registres d'un
  run à l'autre de façon instable, et la réparation du hold amplifie l'écart. Correctif
  durable (plus tard) : étape après la CTS qui ramène `clkbuf_regs_0_clk` sur le tronc
  ou tamponne le tronc. Décision du 22 novembre : reprendre la puce du § 5.11 (hold
  propre, −0,61 ns à 27,5 ns) à partir de `OpenROAD.STAPostPNR` avec `--periode 28.5`
  (≈ +0,39 ns attendus au coin lent, 35,1 MHz) et `--verif`.

**Résultat (reprise à `OpenROAD.STAPostPNR`, 28,5 ns)** : setup **+0,388 ns** au coin
lent (+1,20 typique, +1,03 rapide), hold +0,115 ns au pire (coin rapide), max cap 0,
16 max slew : **STA propre à 28,5 ns (35,1 MHz)**. `generer_puce.py` prend 28,5 ns
par défaut (0022).

Ensuite, `Magic.StreamOut` s'arrête : « Failed to extract PR boundary from GDSII view
of macro 'ino_fetch' » (GDS des macros écrits par KLayout, sans contour PR 189/4).
0022 : `RUN_MAGIC_STREAMOUT`, `RUN_MAGIC_DRC`, `RUN_KLAYOUT_XOR` à faux, comme
l'assemblage ; DRC de signature par KLayout (jeu de règles d'IHP). Pour avoir aussi
le flux et le DRC Magic : ajouter un rectangle 189/4 aux GDS des macros (copies).

Reste pour achever la puce (au 22 novembre ; fait depuis : § 5.13 – 5.14) : DRC KLayout et LVS sur cette puce, puis antennes ; budget d'E/S xSPI (horloge générée
sur SCLK, temps des mémoires, plots) ; délai de garde xSPI ; cellules BSR et BSDL
(liste des plots : `plots.py --md`) ; `RESUME_PC_i` sur 32 bits ; signoff complet (DRC,
LVS).

### 5.13 Vérification finale (23-29 novembre ; patchs 0023 à 0041)

Reprise de la puce du § 5.12 (`RUN_2026-11-22_14-00_repris`, puis `…_repris2`) après
0022 ; patchs 0023 et 0024. Timing inchangé (même layout) ; chute IR 0,34 % sur VDD, 0,23 % sur VSS (coin
rapide, sans `VSRC_LOC_FILES`), VDD et VSS entièrement connectés.

- **DRC KLayout dans LibreLane** : plus de 18 h sur un seul cœur dans « DRC
  connectivity setup » (mode deep, 12 Go), sans indication d'avancement. Arrêté ;
  `--var RUN_KLAYOUT_DRC=false` pour laisser passer le LVS. DRC à faire hors flux
  avec le `run_drc.py` d'IHP sur le GDS de `*-klayout-streamout`, en trois
  processus : `--no_beol --no_density`, `--no_feol --no_density`, `--density_only`
  (pistes si le BEOL traîne : `--disable_extra_rules`, `--table=`). Pas de `--run_mode
  flat` sur la puce entière (mémoire).
- **Extraction Magic** : « Improper layer order » / « No cut layer specified in
  VIARULE » sur les 22 vias de la section `VIAS` du DEF, c'est-à-dire **toutes les vias
  du PDN** (`via1Array` à `via3Array`, `viaTop1Array`) ; extraction sans valeur pour le
  LVS (rails isolés, et la section extraction de la techno elle-même douteuse). Cause :
  la techno `ihp-sg13cmos5l.tech` exige **Magic ≥ 8.3.657**, LibreLane (nix) fournit
  8.3.618 (« The following sections … contained errors »). Les noms LEF sont bons
  (`cut via1 Via1` … `cut via4 TopVia1`). Remède : Magic 8.3.706 compilé dans
  `~/opt/magic-8.3.706` ; le lanceur nix `librelane` remet ses outils en tête du PATH,
  donc lancer `python3 -m librelane …` après `export PATH=$HOME/opt/magic-8.3.706/bin:$PATH`.
  Relance de `Magic.SpiceExtraction` sans erreur.
- **LVS (Netgen) propre** (`RUN_…_repris2`, Magic 8.3.706) : « Circuits match
  uniquely », 45 108 éléments, 48 361 nets. Extraction LibreLane depuis le DEF et les
  vues abstraites : cellules, plots et macros en boîtes noires ; vérifie le câblage du
  sommet jusqu'aux broches des macros (leur contenu relève de leurs propres runs).
- Retours de l'extraction (`magic__illegal_overlap__count` 233, contrôle sauté par
  `--verif`) : « Label VSS / VDD / IOVSS / IOVDD attached to more than one unconnected
  node » sur le TopMetal1 des plots d'alimentation (plusieurs plots par net, reliés
  plus bas ; sans effet, LVS propre) ; « Illegal overlap between obsm3 and metal3 » le
  long du bord intérieur des plots (y ≈ 318 – 320 µm de x ≈ 1 120 à 1 704 et vers
  x ≈ 6 275 ; x ≈ 320 et 7 520 µm à gauche et à droite) : Metal3 du routage contre l'OBS
  Metal3 du LEF des plots. À regarder dans le DRC KLayout (BEOL) sur le GDS, seul juge.
- **Densité** : 140 erreurs après `KLayout.Filler` : `M2Fil.h` 61, `M3Fil.h` 41,
  `M4Fil.h` 37 (couverture < 25 % sur des fenêtres de 800 × 800 µm décalées de 400 µm)
  et `M2.j` (Metal2 global 32,71 % < 35 % ; Metal3 35,49 %, Metal4 38,93 %). Carte
  (`outils/carte_densite.py`) : **pas la couronne**, mais le cœur : fenêtres sur les
  macros à 60 – 70 % en moyenne (ino_system, stack, entier, arith, data_cache,
  decode_*) et entre elles, où le SoC est routé ; couverture la plus basse 17,65 – 19 %.
  Cause : le remplissage du PDK (`sg13cmos5l_filler_Metal.lym`) pose des carrés de
  3,5 µm (4 µm en Metal3 et Metal4) puis de 1 µm au pas de 2,5 µm, en bas à gauche de
  leur empreinte, à 0,42 µm du métal : il lui faut des couloirs libres de 3,3 µm, rares
  dans les zones routées. **0024 : remplissage dense** (`pnr_InO/puce/remplissage/`,
  défaut de `generer_puce.py`) : grands carrés centrés, puis carrés de 1 µm à 0,42 µm
  les uns des autres, centrés, origine par îlot (`auto_origin`) : couloirs de 1,84 µm.
  Essai sur un GDS de synthèse (KLayout 0.28) : zone routée en Metal2 de 10,5 % à 32 %,
  en Metal3 de 8,4 % à 25,4 %, zones libres inchangées (49 %) ; espaces
  remplissage – remplissage, remplissage – métal (0,42) et largeur vérifiés. Règles des
  remplissages : largeur ≤ 5 µm (MxFil.a2), 0,42 µm du métal (MxFil.c), 25 – 75 % par
  fenêtre. Risque : un peu plus de capacité sur les fils (la STA ne voit pas le
  remplissage) ; `--ecart-remplissage` l'éloigne. Relance depuis `KLayout.Filler`.
  0025 : le LibreLane de Vincent refuse `KLAYOUT_FILLER_DEFINES` (« Unknown key »,
  version plus ancienne que la 3.0.17 où la variable existe) ; réglages dans
  `remplissage/reglages.json` (écrit par `generer_puce.py`, lu par `remplir.py`, passés à
  la macro en variables globales Ruby).
  Résultat (`…_repris2`, remplissage en 3 h 15) : **16 erreurs** au lieu de 140, toutes
  `M2Fil.h` (23,8 – 24,5 %, sur entier / system / stack, arith, decode_predict) ;
  Metal3, Metal4 et Metal2 global passent ; LVS toujours propre. **0026 : barres** de
  1 × 4 µm dans le sens préféré (Metal2 et Metal4 verticales, Metal3 horizontale) avant
  les carrés de 1 µm (`--barres-remplissage`, 0 = sans) : sur le GDS de synthèse, couloirs
  routés de 32 % à 38,3 % en Metal2 et de 25,4 % à 40,8 % en Metal3, sans violation ;
  `multi_origin` n'apporte presque rien en plus.
  Premier essai de 0026 arrêté : la machine de Vincent (64 Go) est passée en swap.
  En mode plat, chaque région intermédiaire de la puce pèse plusieurs Go, la passe des
  barres en ajoute une par couche, et Ruby ne libère pas les régions (mémoire C++
  invisible à son ramasse-miettes). **0027** : `forget` sur chaque région dès qu'elle a
  servi, `GC.start` après chaque couche, `verbose` (mémoire après chaque opération dans
  le journal) ; résultat identique sur le GDS de synthèse. Garde-fou conseillé :
  `systemd-run --user --scope -p MemoryMax=56G -p MemorySwapMax=0 python3 -m librelane …`
  (arrêt net au lieu du swap) ; repli `--barres-remplissage 0`.
  Relance avec ce plafond : arrêt au bout de 17 min dans `KLayout.Filler`, journal
  vide (sorties Python tamponnées, perdues à l'arrêt) : on ne sait pas si c'est
  l'Activ du PDK, Metal1 (inchangé) ou les barres. **0028** : sortie ligne à ligne et pic
  de mémoire du processus à chaque phase (`[remplir … s, pic … Go]`) ; mesure hors flux,
  Activ et métal séparément (`-rd no_metal` / `-rd no_activ`).
  Mesure (25 novembre) : **métal seul 9,9 Go de pic, 83 min** (barres comprises ;
  Metal3 : 15 min de barres et 42 min de carrés) ; **Activ / GatPoly seul (macro du
  PDK, inchangée) : arrêté par le plafond de 56 Go**. C'est la macro
  `sg13cmos5l_filler_ActGatP.lym` du PDK qui sature la machine : à plat, elle garde
  ensemble une quinzaine de copies agrandies d'Activ, GatPoly, Cont, pSD… des
  1,1 million de cellules de découplage (le swap du 24 au soir venait de là, pas des
  barres). **0029** : `remplissage/remplissage_activ.lym`, mêmes règles (AFil.c, c1, d,
  i ; GFil.c, d, e), mêmes motifs, même zone, mais zones interdites calculées en mode
  hiérarchique (`deep`) avec `forget`, seul le remplissage à plat ; sur un GDS
  hiérarchique de synthèse, XOR nul avec la macro du PDK (2 071 carrés Activ, 2 072
  GatPoly). `-rd activ_pdk` pour revenir à la macro du PDK. Le GDS rempli fait ≈ 0,5 Go.
  Sur la puce, le mode `deep` ne suffit pas : l'union GatPoly | Cont (97 millions de
  contacts à plat) remonte au sommet (15 millions de polygones hiérarchiques, les
  cellules de découplage se touchant et leurs zones interdites se rejoignant), puis
  une union a tourné toute la nuit (8,4 Go, sans fin). **0030** : Activ / GatPoly
  seulement **hors du cœur** (`coeur` = `CORE_AREA` dans `reglages.json`) : le cœur est
  couvert de rangées de cellules, sans place pour ces motifs (Activ global à 43,98 %
  avec le remplissage du PDK, dont ≈ 6 points de remplissage, surtout entre le cœur et
  les plots) ; quatre bandes disjointes entre le cœur et l'anneau de garde, chacune
  avec une source découpée à la bande + 5 µm, à plat. Grille fixe comme le PDK : sur
  le GDS de synthèse, chaque carré posé est un carré du PDK (aucun en trop), 24 / 31
  carrés de bord de bande en moins sur ≈ 1 770. `--activ-partout` : toute la puce en
  mode deep. À vérifier au rapport de densité : AFil.g2 / g3 (25 – 65 % par fenêtre)
  et AFil.g (≥ 35 % global) sans remplissage Activ dans le cœur.
  Résultat (26 novembre) : remplissage complet en **1 h 35, 11,4 Go de pic** (Activ par
  bandes 9 min) ; **1 erreur de densité** : une fenêtre `M2Fil.h` à 24,72 %
  (4 000 – 4 800 × 800 – 1 600, entièrement sur ino_exec_arith). Densités globales :
  Activ 43,14 %, GatPoly 27,98 %, Metal1 46,27 %, Metal2 39,34 %, Metal3 43,41 %,
  Metal4 48,56 %, TopMetal1 34,38 % (toutes dans leurs limites ; Activ sans
  remplissage dans le cœur : AFil.g, g2, g3 passent). LVS propre, timing inchangé.
  **0031** : barres de plusieurs longueurs, de la plus longue à la plus courte, par
  défaut 12, 8 puis 4 µm (`--barres-remplissage 12,8,4`) : sur le GDS de synthèse,
  couloirs routés en Metal2 de 38,3 % (4 µm) à 40,3 %, en Metal3 de 40,8 % à 43,2 %.
  Résultat : remplissage en 44 min (métal 35 min), Metal2 global 40,26 %, Metal4
  49,72 % ; la fenêtre d'arith passe de 24,72 à **24,92 %** (seule erreur). GDS de
  synthèse « routage » (segments verticaux de Metal2 de 2 à 40 µm, 16 % dessiné) qui
  reproduit ce cas : 24,7 % avec barres et origine par îlot, 24,9 % avec en plus des
  barres en travers, **25,4 % avec `multi_origin`** (+10 % de temps). **0032** :
  `--origine-remplissage multi` par défaut.
  **Résultat (26 novembre au soir) : densité propre (0 erreur)**, LVS propre, timing
  inchangé ; restent les 16 max slew des plots lents (connus) et le DRC complet.
- **DRC KLayout hors flux : `pnr_InO/puce/drc_puce.sh GDS`** (0033). Lecture du jeu
  d'IHP : la « connectivity setup » (le calcul de 18 h sur un cœur) se fait dès que le
  FEOL est vérifié, mais ses seuls usages sont NW.b et NW.b1 (NWell par net), sautés en
  DRC minimal (`--minimum_drc`, règles du contrôle d'IHP). Le script copie le jeu
  dans `pnr_InO/puce/drc/<date>/jeu` et n'y change que
  `CONNECTIVITY_RULES = (FEOL && !PRECHECK_DRC) || …`, puis lance `run_drc.py
  --minimum_drc --no_density --mp N` (jeu découpé en N processus) et résume le
  rapport (`outils/resume_lyrdb.py` : par règle, exemples, cartes). `--complet` :
  toutes les règles, jeu non modifié ; `--antennes` : `--antenna_only`. Le jeu exige
  KLayout ≥ 0.29.11 (non essayé chez Claude, KLayout 0.28).
  Mise au point chez Vincent (0034 – 0036) : `--precheck_drc` (ancien nom de
  `--minimum_drc`), copie du jeu en suivant les liens symboliques (les `rule_decks`
  de sg13cmos5l sont des liens relatifs vers ceux de sg13g2). **Premier DRC minimal
  (26 – 27 novembre, `--mp 8`)** : 29 parties en ≈ 3 h (`angle` 2 h 20, 26 Go) ;
  la partie `nwell` reste dans la « connectivity setup » (la condition demandait aussi
  la connectivité pour la table `nwell`), le jeu `maximal` (règles en plus) aussi.
  Violations : `metal3_filler_Offgrid` 123 960 et `metal4_filler_Offgrid` 177 828,
  toutes dans la bande entre le cœur et l'anneau de garde : l'origine des motifs
  choisie par îlot part des coins des îlots, hors de la grille de 5 nm le long de
  l'anneau de garde et des plots ; `TM1.b` 1 (espace TopMetal1 < 1,64 µm, en
  (5 436,85 ; 1 981,48), entre entier et stack). Rien d'autre dans les 29 parties.
  **0037** : zones de remplissage ramenées sur la grille de 5 nm (retrait de 5 nm,
  accrochage ; essai : 0 forme hors grille au lieu de 4 145, densités inchangées) ;
  `drc_puce.sh` : connectivité sautée pour toute la condition en DRC minimal, jeu
  `maximal` sauté (`--disable_extra_rules`), `--table T` ; `outils/zoom_gds.py`
  (formes d'un GDS autour d'un point, par couche et cellule).
  `TM1.b` vu par `zoom_gds.py` : un fil de signal de TopMetal1 (1,64 µm) routé au
  sommet fait un coude ; entre le haut du coude (y 1 980,82) et le fil horizontal au-
  dessus (y 1 982,14), une encoche de 1,32 µm dans la même forme, donc le même net (le
  LEF n'a pas de règle d'encoche, le routeur ne la voit pas). **0038** : le remplissage
  comble d'abord les encoches de TopMetal1 < 1,64 µm (`notch(1.64, projection)`,
  insérées dans la cellule du sommet ; `-rd sans_encoches` pour ne pas le faire) ;
  essai sur la géométrie relevée : 0 violation, formes fusionnées inchangées (pas de
  pont entre nets). Piège : `output(126, 0)` vers la disposition source vide d'abord
  la couche (tout TopMetal1 effacé à l'essai) : insertion directe des formes.
  **DRC minimal du 27 novembre (après 0037 et 0038)** : plus que
  `metal3_filler_Offgrid` 81 172 et `metal4_filler_Offgrid` 115 140, toujours dans la
  bande (haut, droite, coins). `zoom_gds.py` : petits carrés de la passe 2b à
  x = 7 645,149… (1 nm hors grille), sur les coins de plots `sg13cmos5l_Corner`, au
  métal à 45° : même sur une zone accrochée, l'origine multiple tombe hors grille
  près des bords obliques. **0039** : origine choisie par îlot seulement dans le cœur
  (`coeur` de `reglages.json`), grille fixe dehors (zones disjointes, empreintes
  centrées) ; essai avec coins à 45° : 60 carrés hors grille → 0, aucun espace
  violé, densités inchangées dans le cœur. `drc_puce.sh` écrit le résumé même quand
  `run_drc.py` sort en erreur (violations). Tout le reste du DRC minimal est propre
  (TM1.b corrigé, `nwell` sans connectivité).
  Attention : le DRC du 28 au matin, qui semblait valider 0039, avait lu
  `…_repris2/60-klayout-sealring/tahx_puce.gds` (avant le remplissage) : 0039 n'est
  pas encore vérifié sur la puce. **0040** : `drc_puce.sh` accepte un dossier de run
  (prend `final/gds/*.gds`), affiche date et taille du GDS, et prévient si ce n'est
  pas un `final/gds`.
- **Antennes** (27 – 28 novembre). Avant : 918 réseaux (TopMetal1 jusqu'à 17 fois la
  limite, longs fils du SoC entre macros). `--avec-antennes --drt-antennes 1`, repris
  après le routage global : 1 385 diodes, 148 restants, mais setup −1,38 ns et 252 max
  slew : la reprise à `OpenROAD.RepairAntennas` depuis l'état du **routage global**
  sautait `OpenROAD.RepairDesignPostGRT` (≈ 4 900 tampons). Reprise depuis l'état de
  `…-openroad-repairdesignpostgrt` (`RUN_2026-11-28_antennes`) : 911 diodes, **48
  antennes**, routage en 5 passes, densité et LVS propres, max slew 16 ; setup lent
  −0,091 ns (tour de READY, avec une cellule de hold de 0,77 ns), hold rapide
  −0,074 ns (`_37197_ → _37205_`, `_37198_ → _37206_`, voisines à 2 portes, entrées D
  à longues antennes Metal2). Dernier run `RUN_2026-11-28b_antennes` : même état,
  `--drt-antennes 2 --marge-hold 0.2`, 28,5 ns (le setup se rattrape au besoin par
  la seule STA à 28,6 ns).
  Le 28b avait gardé l'ancienne configuration (`generer_puce.py` non relancé : son
  `metrics.json` était celui du 28 au chiffre près) ; refait en
  `RUN_2026-11-28c_antennes` (§ 5.14).

### 5.14 État final de la puce (29 novembre ; patch 0041)

**Run final : `pnr_InO/puce/runs/RUN_2026-11-28c_antennes`**, GDS
`final/gds/tahx_puce.gds` (rempli). Chaîne des runs :
1. `RUN_2026-11-22_14-00-44` : placement, CTS (`CTS_CLK_MAX_WIRE_LENGTH` = 1000),
   routage global, `RepairDesignPostGRT`, routage (§ 5.11) ;
2. `RUN_2026-11-22_14-00_repris` puis `_repris2` : reprises à `STAPostPNR` à 28,5 ns,
   remplissage, densité, LVS (§ 5.12 – 5.13) ;
3. `RUN_2026-11-28c_antennes` : `--with-initial-state` = `state_out.json` de
   `…-openroad-repairdesignpostgrt` (du run 1), `--from OpenROAD.RepairAntennas`,
   `--avec-antennes --drt-antennes 2 --marge-hold 0.2`, 28,5 ns ; puis STA seule à
   28,7 ns (`--from OpenROAD.STAPostPNR --to OpenROAD.STAPostPNR`).
   À garder : runs 1, `_repris2` (référence avant antennes) et 28c ; `_27_antennes`,
   `_28_antennes`, `_28b_antennes` peuvent partir (vérifier qu'aucun `state_in.json`
   ne pointe vers `_repris` avant de le supprimer).

| contrôle | résultat |
|---|---|
| STA (28,7 ns, 34,8 MHz) | setup +0,0706 ns (coin lent), hold +0,0517 ns (coin rapide), 0 violation de timing |
| max slew / max cap | 18 max slew au coin lent, acceptés (voir plus bas) |
| antennes (contrôle d'IHP, `drc_puce.sh --antennes`) | **0** (971 diodes ; 5 réseaux au-dessus de la règle du LEF d'OpenROAD, de 0 à 47 %, acceptés par le jeu d'IHP) |
| DRC minimal d'IHP (`drc_puce.sh`) | **0** violation (hors grille, TM1.b corrigés) |
| densité (`KLayout.Density`) | **0** erreur (remplissage `remplir.py` : environ 51 min, 11,4 Go) |
| LVS (Magic 8.3.706 + Netgen, connexions des cellules et macros) | propre |
| chute IR | 0,34 % sur VDD, 0,23 % sur VSS (mesurée sur `_repris2`, § 5.13) |

Max slew acceptés : 12 plots lents à 4 mA chargés de 5 pF (GPIO0-7, MEM_RESET_A/B#,
TDO, UART_TX ; jusqu'à 7,7 ns pour 3,5 de limite : charge supposée du SDC, § 5.6) ;
`p_scl` (7 ps au-delà ; en I2C le front montant vient du rappel) ; deux réseaux internes au
coin lent seulement (`_26848_` → `wire32711` / `max_length21665` 2,92 ns, `_21419_` →
`_21423_` 2,57 ns pour 2,51), chemins avec marge et fronts comptés par la STA ; les
corriger demanderait une retouche après routage que le flux ne fait pas.

Refaire la puce depuis la configuration (0041 : défauts de `generer_puce.py` = 28,7 ns,
`RepairAntennas` gardée, `--drt-antennes 2`, `--marge-hold 0.2`, DRC KLayout hors
flux même avec `--verif`) :
```
./extraire_soc.sh            # sous bash
python3 plots.py
python3 generer_puce.py --decale ino_exec_arith=0,-120 \
   --molle 3730,1609,5231,1897 --molle 5055,1897,5231,2369 --verif
export PATH=$HOME/opt/magic-8.3.706/bin:$PATH      # Magic >= 8.3.657 pour le LVS
systemd-run --user --scope -p MemoryMax=56G -p MemorySwapMax=0 \
   python3 -m librelane config_puce_v11h.yaml
./drc_puce.sh runs/<run> --mp 8                # DRC minimal, 2 h 30 à 3 h, 40 Go
./drc_puce.sh runs/<run> --antennes --mp 8 --sortie drc/antennes_<run>   # environ 4 h, 21 Go
```
Le flux n'est pas reproductible au bit près d'un run complet à l'autre (racine de
l'arbre des registres placée de façon instable par la CTS, § 5.12) : pour retoucher la
puce actuelle, repartir des états du run 1 comme au point 3.

Reste (hors vérification) : budget d'E/S xSPI (horloge générée sur SCLK, temps des
mémoires, plots) ; délai de garde xSPI ; cellules BSR et BSDL (`plots.py --md`) ;
`RESUME_PC_i` sur 32 bits ; réponse d'IHP sur la cavité du QFN64 (puce 7,84 × 5,00 mm,
§ 1) ; correctif durable de la racine de l'arbre des registres (§ 5.12) ; étape après
routage pour les deux max slew internes, si on veut les supprimer.

### 5.15 Budget d'E/S xSPI (29 novembre ; patch 0042)

Note d'explication des trois points restants avant fabrication (budget xSPI, délai de
garde, BSR et BSDL) : `NOTE_AVANT_FABRICATION_TAHX.md`, à la racine et dans le Project.
Mémoires de référence : flash **ISSI IS25LX512M**, et PSRAM **AP Memory
APS12808L-3OBM**, ou ISSI IS66WVO32M8BLL si le contrôleur reçoit le format d'adresse
ligne / colonne d'ISSI (note § 1.7). Sur la carte, un tampon rapide est nécessaire sur
SCLK, pour la pente qu'exige l'IS25LX.
`pnr_InO/puce/budget_xspi/` : `memoires.json` et `budget_xspi.py`, avec les sous-commandes
`sdc` (écrit `tahx_puce_xspi.sdc`, SCLK en horloge générée), `pente` et `marges`.
`generer_puce.py --sdc-xspi` fait la STA de signature avec ce SDC. Le SDC a été essayé
avec OpenSTA sur une netlist d'essai faite des cellules et des plots d'IHP : l'horloge
générée est retrouvée à travers `sclk_f`, le multiplexeur et le plot. **Résultat
(`RUN_2026-11-29_budget_xspi`, STA seule sur le dessin de 28c, 28,7 ns) : le budget
passe avec SAMPLE = 1**, aux trois coins et sur les deux ports. Entrées : au moins
+7,6 ns d'établissement et +4,1 ns de maintien. Sorties : +0,11 ns au pire, sur
`XA_CS0_N` au coin lent, avec une contrainte de CS# pessimiste (`tSHCH`) ; ailleurs
+2,6 ns ou plus. SAMPLE = 0 et 2 ne conviennent pas. Tableau et restes : note § 1.6.

### 5.16 Décisions du 29 novembre au soir ; ce qui reste avant la fabrication

- Délai de garde xSPI laissé au logiciel ; BSR et BSDL reportés après le premier
  silicium. Le GDS de `RUN_2026-11-28c_antennes` reste celui à déposer. ARCHI § 4.4 et
  § 5.1, et `vhdl_SoC/LISEZMOI.md`, sont mis à jour.
- Mémoires de référence : flash IS25LX512M et PSRAM **APS12808L-3OBM**. L'OctalRAM ISSI
  demanderait un format d'adresse, donc un nouveau dessin.
- Reste avant le dépôt (note § 4) :
  1. boîtier : réponse d'IHP et schéma de câblage ;
  2. exigences de dépôt d'IHP, dont le jeu de DRC qui fait foi ;
  3. GDS réels et LVS des macros ;
  4. STA de contrôle avec l'APS ;
  5. bancs avec les vraies mémoires : démarrage IS25LX, APS, écart de CS#, mémoire
     débranchée ;
  6. budget du démarrage SPI 1S ;
  7. souhaitable : simulation de la netlist finale.
- Point 5, pour la flash (patch 0045) : profil `IS25LX` du modèle de mémoire, banc
  `S2b_XSPI_IS25LX` (84 vérifications : démarrage, passage en octal, effacement et
  programmation, mémoire débranchée, CS# haut au moins 114,8 ns), et `S13_TAHX_SOC` qui
  démarre avec cette flash ; suite complète 61 tests OK, cycles des B_* inchangés. La
  PSRAM APS attend sa fiche complète (note § 4, point 5).

### 5.17 Nouveau dessin : contrôleur xSPI étendu, BSR (4 décembre ; patch 0046)

Le GDS de `RUN_2026-11-28c_antennes` n'est plus celui à déposer. Les PSRAM de
référence imposaient un RTL nouveau (note § 4 bis) : on en profite pour le BSR.
- **xSPI** : CFG2_CS0 / CFG2_CS1 (registres 6, 7), IND_CMD bit 29 ; nuls au RESET.
  Bancs : `S2c_XSPI_PSRAM` (OctalRAM ISSI et APS12808L), `S2_XSPI` et
  `S2b_XSPI_IS25LX` inchangés.
- **BSR** : `vhdl_SoC/S14_SOC_BSR.vhd` ; `S14a_SOC_BSR_TABLE.vhd` et `S15_TAHX_SOC.vhd`
  sont écrits par `plots.py --bsr` ; l'ancien sommet devient `TAHX_SOC_NOYAU`
  (`S13_TAHX_SOC.vhd`) ; BSDL `pnr_InO/puce/tahx_puce.bsdl` écrit par `plots.py --bsdl`.
  Banc `S13_TAHX_SOC` : 140 vérifications.
- **Instances des macros** : `u_soc.u_noyau.u_tahx_1.*` (`PREFIXE_INST` de
  `generer_puce.py`). Les états des anciens runs ne sont plus réutilisables.
- **SDC** : rien à changer. Le BSR est dans le domaine `tck`, asynchrone de `clk` et de
  `clk_ext` ; la cellule d'observation de CLK prend `p_clk/p2c` comme donnée. Le
  multiplexeur EXTEST s'ajoute sur les chemins des plots : il faudra refaire le budget xSPI.
- **Commande** : la même qu'au § 5.14. Il faut relancer `extraire_soc.sh` (sous bash)
  et `plots.py` avant `generer_puce.py`.
- Suite complète : 62 tests OK (avec `S2c_XSPI_PSRAM`), cycles des B_* inchangés.

### 5.18 Dessin à 31,25 ns : hold et arbre d'horloge (5-6 décembre ; patch 0047)

**Run `RUN_2026-12-05_12-31-03`** (0046, `--periode 31.25`, 32 MHz) :

| coin | setup | hold |
|---|---|---|
| lent | **+0,46 ns** | −0,26 (2 violations) |
| typique | +0,75 | −0,53 (8) |
| rapide | +0,86 | **−0,65**, TNS −5,5 (40) |

LVS, densité et routage propres ; IR 4,4 mV ; DRC d'antennes d'IHP : 0 (9 selon
OpenROAD, 1 101 diodes) ; 273 max fanout (16 de plus qu'avant : commandes du BSR vers
101 cellules), 14 max slew. Le setup gagne 1,65 ns sur 2,55 d'allongement de période
(le dessin a changé : BSR, contrôleur étendu).
- **Hold : 50 violations, toutes `clk` → `clk`** (TCK n'y est pour rien). Départs :
  `u_i2c.cmdf[*]`, `u_i2c.etape[0]`, `u_xspi_a.ctrl.nrx[1]` ; arrivées :
  `u_soc._0287_[*]` (vraisemblablement le registre de lecture des périphériques,
  multiplexeurs en cascade) et `u_xspi_a.ctrl.tampon[*]`. Pire chemin : 0,43 ns de
  logique ; horloge de départ à 1,92 ns (`clkbuf_leaf_184`), de capture à 2,97 ns : les
  deux branches sont communes jusqu'à `clkbuf_5_20_0` (1,51 ns), puis
  `clkbuf_6_41_0` → net de **0,77 pF** (1,77 ns de transition, 0,89 ns de fil) →
  `wire31152` → `wire31151` → `clkbuf_leaf_187`. Même défaut qu'au § 5.10.
- **Réparation après le routage global** : 2 312 extrémités sous la marge,
  « Unable to repair all hold checks within margin » (RSZ-0064), 54 tampons ; le pire
  reste à −1,909 ns (`_38138_/D`) plus de 1 300 itérations : les tampons qui
  dégraderaient le setup sont refusés (`-setup_margin`). Runs précédents : 4 décembre
  2 074 extrémités, RSZ-0064, 15 tampons (hold final propre par chance) ; 28c 1 893,
  réparation complète, 62 tampons.
- **Arbre** (`arbre_horloge.py`, ODB de la CTS et final identiques) : racine
  `clkbuf_regs_0_clk` en (3 499 ; 1 885), sous `data_cache`, nets de tronc de 1 806 et
  1 746 µm ; une vingtaine de nets de l'arbre entre 1 033 et 1 806 µm malgré
  `CTS_CLK_MAX_WIRE_LENGTH` = 1000.
- **Cause** (`cts.tcl` de LibreLane 3.0.17) : `clock_tree_synthesis`, puis
  `repair_clock_nets -max_wire_length`, **puis** la légalisation (`dpl.tcl`). Journal de
  la CTS : 64 tampons dans 27 nets (RSZ-0048), légalisation : déplacement maximal
  **940 µm** (moyenne 0,5). Les tampons de `repair_clock_nets` sont posés sur la ligne
  droite, en travers des macros, puis repoussés au bord le plus proche : `wire31122` en
  x = 2 769 (bord gauche de `decode_predict`, 2 780), `wire31123` en x = 3 901 (couloir
  `decode_predict` / `decode_queue`), la racine en y = 1 885 (bas de `data_cache`,
  1 897). Plus rien ne recoupe les fils. **Cela remplace le diagnostic du § 5.12**
  (« la CTS place la racine de façon instable ») : la position finale dépend de la
  macro sur laquelle tombe le tampon, donc du placement des registres, d'un run à l'autre.
- `CTS_OBSTRUCTION_AWARE: true` (run `RUN_2026-12-05_18-45-49`) : « CTS-0128
  -obstruction_aware is obsolete », l'option est déjà toujours active dans OpenROAD
  (elle ne vaut que pour les tampons de la CTS, pas pour ceux de `repair_clock_nets`) ;
  `metrics.json` identique au chiffre près. Ne pas réessayer. Les DRC de ce run
  valent pour le précédent (même dessin) : antennes d'IHP 0.

**0047 : étape `TAHX.ReparerHorloge`** (greffon `pnr_InO/puce/librelane_plugin_tahx/`),
insérée après `OpenROAD.CTS` par `generer_puce.py` (`meta.substituting_steps`,
`"+OpenROAD.CTS": TAHX.ReparerHorloge`) : `repair_clock_nets -max_wire_length
TAHX_HORLOGE_FIL_MAX` (1000 µm) **sur les positions légalisées**, puis `dpl.tcl`,
`TAHX_HORLOGE_TOURS` fois (3). À chaque tour, le journal de l'étape écrit (lignes
`[INFO] TAHX`) le nombre de nets de l'arbre de plus de 1 000 µm (demi-périmètre des
broches), les dix plus longs et la position de `clkbuf_regs_0_clk`. LibreLane charge
les paquets `librelane_plugin_*` de `sys.path` : lancer `python3 -m librelane` depuis
`pnr_InO/puce` (`python3 -m librelane --version` affiche le greffon) ;
`--sans-horloge` pour revenir au flux d'avant, `--tours-horloge N`. Vérifié chez
Claude avec LibreLane 3.0.17 en Python (greffon trouvé, étape enregistrée et insérée
dans le flux Chip, variables sans conflit) ; **pas avec OpenROAD**. Aussi :
`generer_puce.py` à 31,25 ns par défaut, `budget_xspi.py marges --periode` à 31,25.
- **Essai rapide** sur l'état de la CTS d'un run existant (quelques minutes), avant un
  run complet :
  ```
  python3 generer_puce.py --decale ino_exec_arith=0,-120 \
     --molle 3730,1609,5231,1897 --molle 5055,1897,5231,2369 --verif
  python3 -m librelane --manual-pdk --pdk-root $PDK_ROOT config_puce_v11h.yaml \
     --run-tag essai_horloge --from TAHX.ReparerHorloge --to TAHX.ReparerHorloge \
     -i $(ls -d runs/RUN_2026-12-05_18-45-49/*-openroad-cts)/state_out.json
  grep -h "TAHX" runs/essai_horloge/*reparerhorloge*/*.log
  ```
  Attendu : les nets de plus de 1 000 µm disparaissent au fil des tours. Limite : un
  tampon d'un tour peut lui aussi tomber dans une macro et être repoussé ; si des nets
  longs restent après trois tours, regarder lesquels (`arbre_horloge.py` sur l'ODB de
  l'étape) avant de lancer le run complet.
- Après le run complet : `grep -hE "RSZ-0046|RSZ-0064|RSZ-0032"` dans le journal de
  `ResizerTimingPostGRT` (pas de RSZ-0064 attendu), STA, DRC minimal et d'antennes,
  budget xSPI (`--sdc-xspi`, STA seule, `marges`).
- **Essai rapide fait** (`runs/essai_horloge`, état de CTS de `RUN_2026-12-05_18-45-49`,
  24 s) : nets de l'arbre de plus de 1 000 µm 21 → 13 → 6 → 7 (24, 14 et 5 tampons ;
  le plus long 1 806 → 1 213 µm) ; la légalisation repousse encore des tampons de
  ≈ 560 µm, d'où le plateau au troisième tour ; racine inchangée en (3 498 ; 1 882),
  son tronc tamponné. Résultat du run complet : § 5.19.

### 5.19 Puce vérifiée à 31,25 ns (7 décembre ; patch 0048)

**Run à déposer : `pnr_InO/puce/runs/RUN_2026-12-06_17-49-09`**, GDS
`final/gds/tahx_puce.gds` (rempli) ; 0046 (BSR, xSPI étendu) et 0047 (étape
`TAHX.ReparerHorloge`, 31,25 ns), run complet depuis la configuration, sans reprise.
Réparation du hold après le routage global : 2 298 extrémités sous la marge, **réparation
complète** (pas de RSZ-0064), 29 tampons.

| contrôle | résultat |
|---|---|
| STA (31,25 ns, 32 MHz) | setup **+0,613 ns** (coin lent ; typique +0,97, rapide +1,03), hold **+0,090 ns** (coin rapide ; lent +0,38, typique +0,20), 0 violation |
| budget xSPI (`RUN_2026-12-06_budget_xspi`, STA seule) | **SAMPLE = 1 sûre** aux trois coins, deux ports ; sorties ≥ +4,23 ns (`XA_CS0_N`, lent), entrées ≥ +9,64 ns d'établissement et +4,23 ns de maintien (note § 1.6) |
| DRC minimal d'IHP (`drc_puce.sh`) | **0** |
| antennes (contrôle d'IHP, `drc_puce.sh --antennes`) | **0** (1 128 diodes ; 18 réseaux au-dessus de la règle d'OpenROAD, acceptés par le jeu d'IHP) |
| densité (`KLayout.Density`) | **0** erreur |
| LVS (Magic 8.3.706 + Netgen) | propre |
| routage détaillé | 0 DRC (5 passes) |
| chute IR | 4,4 mV sur VDD, 3,1 mV sur VSS (coin rapide) |

Max slew acceptés (15, coin lent), comme au § 5.14 : les 12 plots lents à 4 mA sous
5 pF (GPIO0-7, MEM_RESET_A/B#, TDO, UART_TX : 7,3 à 7,7 ns pour 3,5) ; `p_scl` (1,7 ps
au-delà) ; un net interne, `_27971_/Y` → `wire33441/A`, 2,96 ns pour 2,51, au coin lent
seulement, compté par la STA. 271 max fanout : feuilles d'horloge de `clk` et de `tck`
(13 à 16 pour 8). 4 nets flottants, `magic__illegal_overlap__count` 177 : connus
(§ 5.13). Le budget xSPI montre 25 max slew : les plots xSPI chargés par les mémoires
(pente de SCLK, tampon sur la carte, note § 1.7).

Refaire la puce :
```
./extraire_soc.sh            # sous bash
python3 plots.py --bsr --bsdl
python3 generer_puce.py --decale ino_exec_arith=0,-120 \
   --molle 3730,1609,5231,1897 --molle 5055,1897,5231,2369 --verif
export PATH=$HOME/opt/magic-8.3.706/bin:$PATH
systemd-run --user --scope -p MemoryMax=56G -p MemorySwapMax=0 \
   python3 -m librelane --manual-pdk --pdk-root $PDK_ROOT config_puce_v11h.yaml
./drc_puce.sh runs/<run> --mp 8
./drc_puce.sh runs/<run> --antennes --mp 8
```
puis le budget xSPI (note § 1.6). LibreLane est lancé depuis `pnr_InO/puce` (greffon).
Le flux est déterministe à entrées identiques (deux runs du 5 décembre identiques au
chiffre près) ; garder ce run et ses entrées (commit de 0046 à 0048).

À garder : `RUN_2026-12-06_17-49-09`, `RUN_2026-12-06_budget_xspi`, et les dossiers
`drc/` de leurs deux DRC. `RUN_2026-12-05_12-31-03`, `RUN_2026-12-05_18-45-49` et
`runs/essai_horloge` peuvent partir ; le dessin du 28c (`RUN_2026-11-28c_antennes`)
n'est plus à déposer (pas de BSR ni de xSPI étendu).

## 6. Plus tard : au-delà de 36 MHz (option 2)

Couper par des registres : donnée chargée (entier ou sortie de data_cache, +1 cycle de
chargement), `decode_slot` (entrée de stack ou sortie de decode_queue), poignée de main
`issue_ready` (tampon de découplage) ; `limits_o` de system sort 9,1 ns après
l'horloge. À peser contre la perte en cycles par instruction ; à grouper avec les
relances de l'option A (§ 4).

## 7. Patchs du 16-18 novembre (sur `a22ab8b`)

0001 RTL d'exec_entier sans reset combinatoire ; 0002 `tahx_1.sdc`, `generer_config.py
--sdc` / `--periode 27.5` ; 0003 extraction de `ino_exec_entier.v`, correction
d'`extraire_units.sh` ; 0004 `pnr_InO/outils/comparer_lib.py` ; 0005 cette passation.

Série du 18 novembre au soir (sur `43bef65`, `RTL_SoC_complet`) : 0001 `extraire_soc.sh`
et `src/tahx_soc_sommet.v` ; 0002 `plots.py`, `generer_puce.py`, `tahx_puce.sdc`,
`ip/bondpad_70x70`, `LISEZMOI.md` (`git apply` : patch binaire pour le GDS du plot de
soudure) ; 0003 cette passation.

Série du 19-21 novembre (suite de la précédente) : 0004 `extraire_soc.sh` compare les
ports ; 0005 `pdn_peigne.tcl`, fenêtre `PEIGNE_PORTEE_GRILLE` ; 0006 diagnostic
`x[champ]` ; 0007 rail sans attache d'un côté = avertissement ; 0008
`hierarchie_zone.py`, `--molle`, `--densite`, `--padding` ; 0009 `--nets`, `--decale` ;
0010 `--drt-antennes`, `--diodes` ; 0011 fil gardé sur `p2c` des DQS ; 0012 RWDS en
entrée, latence variable ; 0013 cette passation ; 0014 READY indépendant de l'adresse
(`INO_ATTRIBUTS`, `SOC_REGISTRES`), SDC (faux chemins de maintien, SCLK),
`--marge-hold`, passation § 5.6 ; 0015 `outside` par masques en bascules,
réparations après routage global activées, passation § 5.7 ; 0016
`arbre_horloge.py`, `generer_puce.py --var`, passation § 5.8 ; 0017 contrôle du
fichier dans `arbre_horloge.py`, passation (cause de l'écart d'horloge) ; 0018
`DEBUG_MODULE` sans `M_READY` dans la prise de la réponse, `generer_puce.py` :
`CTS_CLK_MAX_WIRE_LENGTH` = 2000 par défaut, passation § 5.9 ; 0019 `rdata` de la
réponse par OU (`INO_ATTRIBUTS`), `arbre_horloge.py` sans `getId`, passation § 5.10 ;
0020 `CTS_CLK_MAX_WIRE_LENGTH` = 1000 par défaut, passation § 5.11 ; 0021 passation
§ 5.12 ; 0022 28,5 ns par défaut, sans flux ni DRC Magic ; 0023 `carte_densite.py`,
passation § 5.13 ; 0024 remplissage dense, LVS propre (§ 5.13) ;
0025 réglages du remplissage sans `KLAYOUT_FILLER_DEFINES` ; 0026 barres de remplissage ; 0027 mémoire du remplissage ; 0028 journal du remplissage ; 0029 remplissage Activ en mode hiérarchique ; 0030 Activ / GatPoly hors du cœur ; 0031 barres de plusieurs longueurs ; 0032 origine multiple par défaut ; 0033 `drc_puce.sh`, `resume_lyrdb.py` ; 0034 – 0036 mise au point de `drc_puce.sh` ;
0037 remplissage sur la grille de 5 nm, `zoom_gds.py` ; 0038 encoches de TopMetal1 comblées ; 0039 origine par îlot seulement dans le cœur ; 0040 `drc_puce.sh` prend un dossier de run ; 0041 défauts finaux de
`generer_puce.py`, passation § 5.14 ; 0042 budget d'E/S xSPI (`budget_xspi/`,
`--sdc-xspi`), note avant fabrication, passation § 5.15 ; 0043 résultat du budget xSPI ; 0044 décisions (garde logicielle, BSR
reporté), reste avant fabrication (§ 5.16) ; 0045 profil IS25LX du modèle de mémoire, banc
`S2b_XSPI_IS25LX`, `S13_TAHX_SOC` avec cette flash ; 0046 CFG2 du contrôleur xSPI (PSRAM ISSI et
APS), modèle `PSRAM_XSPI_REELLE`, banc `S2c_XSPI_PSRAM`, BSR et BSDL, nouveau dessin (§ 5.17) ; 0047
étape `TAHX.ReparerHorloge` (greffon `librelane_plugin_tahx`), 31,25 ns par défaut
(§ 5.18) ; 0048 puce vérifiée à 31,25 ns (§ 5.19).

## 8. Outils

| outil | rôle |
|---|---|
| `pnr_InO/outils/comparer_lib.py A.lib B.lib [--charge 0.05] [--arc DE>VERS]` | arcs de deux `.lib` d'une macro : propres à chacun, hausses, baisses, arcs suivis (nouveau) |
| `pnr_InO/assemblage/tahx_1.sdc` | SDC du sommet (§ 3, nouveau) |
| `pnr_InO/etat_macros.sh [--extraire M]` | macros périmées par rapport au RTL ; réécrit `src/<m>.v` |
| `pnr_InO/vues_macros.sh M RUN` | vues d'une macro routée (LEF, netlist, SPEF, `.lib`, provenance) |
| `pnr_InO/outils/config_run.py RUN [--contre RUN2] [--yaml f]` | config d'un run (`resolved.json`), comparaison de deux runs |
| `pnr_InO/outils/cellules_chemin.py rpt [odb] [--chemin N] [--svg f]` | retard d'un chemin par famille de cellules (hold, rebuffer, wire…), positions, dessin ; marche sur l'assemblage et la puce |
| `synth_InO/sta/assemblage/latences_macros.sh slow` | latences internes L des 8 macros (`LAT`, `LATSRAM`) |
| `releve_chemins.tcl` + `texte_vers_chemins.py` | relevé des traversées sans `arrivals()` |
| `rebudgeter.py` | `--lat`, `--ecart`, `--gmin M=G`, `--critiques N`, `--exclure MOTIF`, `--macros` |
| `verifier_budgets.py` | contrôle des SDC de macro écrits |
| `pnr_InO/assemblage/generer_config.py` | `--lef vues`, GDS de `PROVENANCE_VUES.txt`, `--sans ETAPE`, `--sdc`, `--periode` ; `--avec-alim` : `--obs peigne` et `PDN_CFG: pdn_peigne.tcl` (§ 4) |
| `pnr_InO/assemblage/pdn_peigne.tcl` | grille du PDK + peignes de raccord des macros par les bords (option B, § 4) |
| `pnr_InO/outils/essai_peigne/` | essai du peigne sans LibreLane (`PDK_ROOT=... ./lancer.sh`) |
| `pnr_InO/puce/extraire_soc.sh` | sommet `TAHX_SOC` hors macros, contrôle des boîtes noires (§ 5.3) |
| `pnr_InO/puce/plots.py [--md]` | brochage, `src/tahx_puce.v` (§ 5.3) |
| `pnr_InO/puce/generer_puce.py` | configuration de la puce, flux Chip : `--anneau`, `--marge`, `--verif`, `--avec-antennes`, `--molle x1,y1,x2,y2`, `--decale M=dx,dy`, `--densite`, `--padding`, `--drt-antennes N`, `--diodes`, `--marge-hold NS`, `--sans-reparations-grt`, `--var CLE=VALEUR`, `--remplissage dense\|pdk`, `--ecart-remplissage`, `--origine-remplissage`, `--sans-horloge`, `--tours-horloge N` ; 31,25 ns par défaut |
| `pnr_InO/puce/librelane_plugin_tahx/` | greffon LibreLane : étape `TAHX.ReparerHorloge` après `OpenROAD.CTS` (§ 5.18) ; LibreLane lancé depuis `pnr_InO/puce` |
| `pnr_InO/puce/remplissage/remplir.py` (KLayout) | remplissage dense de la puce (`KLAYOUT_FILLER_SCRIPT`, § 5.13) |
| `pnr_InO/puce/budget_xspi/budget_xspi.py sdc\|pente\|marges` | budget d'E/S xSPI : SDC avec horloge générée sur SCLK, pente de SCLK, marges et SAMPLE sûres (§ 5.15) |
| `pnr_InO/puce/drc_puce.sh GDS [--mp N] [--complet] [--antennes]` | DRC KLayout d'IHP hors flux, minimal par défaut sans la connectivité inutile (§ 5.13) |
| `pnr_InO/outils/resume_lyrdb.py rapport.lyrdb` | rapport DRC KLayout : violations par règle, exemples, cartes |
| `klayout -b -r pnr_InO/outils/zoom_gds.py -rd gds=F -rd x=X -rd y=Y [-rd r=6] [-rd couches=126/0,…]` | formes d'un GDS autour d'un point, par couche, avec leur cellule |
| `pnr_InO/outils/arbre_horloge.py -- odb [--racine p_clk/p2c] [--long 800]` (OpenROAD) | arbre d'horloge : étages et longueur vers chaque macro, registres (répartition, plus loin), nets longs de l'arbre |
| `pnr_InO/outils/hierarchie_zone.py -- odb [--zone x1,y1,x2,y2] [--nets]` (OpenROAD) | marqueurs et surface par bloc RTL dans une zone ; `--nets` : nets par extrémités réelles (tampons traversés) |
| `pnr_InO/outils/carte_densite.py rapport.lyrdb [--config yaml] [--case 200]` | densité KLayout : fenêtres en défaut par règle, couverture, part sur les macros, cartes (§ 5.13) |

## 9. À retenir du flux LibreLane

- `pin_order.cfg` sans commentaire, `@bit_major` en tête ; ne pas mettre tous les bus
  d'une macro sur un côté.
- `metrics.json` intermédiaires : seul le coin rapide y est recalculé ; `STAPostPNR` fait
  foi. Un `summary.rpt` de macro mesure les écarts aux budgets du SDC de la macro.
- Assemblage : `--sans OpenROAD.RepairAntennas` (GRT-0183) ; GDS réels exigés.
- `Checker.DisconnectedPins` : une instance est critique si aucune de ses sorties n'est
  reliée (un `p2c` de plot inutilisé suffit à arrêter le flux).
- `DRT_ANTENNA_REPAIR_ITERS` (3 par défaut) relance un routage détaillé complet à
  chaque tour.
- La techno Magic de sg13cmos5l exige Magic ≥ 8.3.657 ; LibreLane (nix) fournit
  8.3.618, qui charge mal la techno sans s'arrêter (vias du PDN perdues à
  l'extraction). Magic plus récent en tête du PATH et `python3 -m librelane` (le
  lanceur `librelane` remet les outils nix en tête). Le DRC KLayout de la puce entière
  ne tient pas dans le flux (connectivité sur un cœur) : `RUN_KLAYOUT_DRC` à faux et
  `run_drc.py` d'IHP à part.
- `cts.tcl` appelle `repair_clock_nets` **avant** la légalisation : ses tampons
  tombés sur une macro sont repoussés (jusqu'à 940 µm) et les fils d'horloge restent
  longs (§ 5.18). `CTS_OBSTRUCTION_AWARE` est sans effet (CTS-0128, option obsolète,
  déjà active). Une étape se greffe par `meta.substituting_steps` (`"+ID"` : après,
  `"-ID"` : avant) et un paquet `librelane_plugin_*` dans `sys.path`.
- `RUN_POST_GRT_DESIGN_REPAIR` et `RUN_POST_GRT_RESIZER_TIMING` sont faux par défaut :
  sans eux, les variables `GRT_DESIGN_REPAIR_*` et `GRT_RESIZER_*` n'ont aucun effet.
- Ne pas reprendre (`--from`) un run d'un dossier de macro renommé (chemins absolus).
- Marge de hold après le routage global : 0,05 (0,2 seulement pour data_cache).
- Avant de changer les vues d'une macro : étiquette git, puis `vues_macros.sh`,
  `generer_config.py` (vérifier le GDS affiché).
- Autres documents du Project : `ETUDE_VITESSE_TAHX_InO.md`,
  `PASSATION_VITESSE_TAHX_InO.md`, `PASSATION_TAHX_InO_silicium.md`,
  `FLOORPLAN_TAHX_v11h.md`.
