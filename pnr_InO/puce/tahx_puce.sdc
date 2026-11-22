# SDC de la puce TAHX (tahx_puce : plots autour de TAHX_SOC), 18 novembre 2026.
# PNR_SDC_FILE et SIGNOFF_SDC_FILE de config_puce_<plan>.yaml (generer_puce.py).
#
# Reprend les hypotheses de assemblage/tahx_1.sdc pour le coeur : periode CLOCK_PERIOD
# (27,5 ns), incertitude 0,5 / 0,1 ns, sans derate, propagation laissee au flux (ce
# fichier ne doit contenir aucune commande de propagation, ni son nom, meme en
# commentaire : io.tcl de LibreLane cherche ces chaines dans le texte).
#
# Horloges
#  - clk : sur la sortie p2c du plot CLK (comme le gabarit de puce d'IHP) ; le retard
#    du plot d'entree n'est donc pas dans la latence (ecart commun a toutes les E/S,
#    a reprendre pour le budget d'E/S xSPI) ;
#  - tck : JTAG, sur p2c du plot TCK, PERIODE_TCK (100 ns, 10 MHz ; le TAP suppose
#    TCK <= CLK) ; asynchrone de clk : la traversee se fait par CMD_BASCULE,
#    resynchronisee par deux bascules dans DEBUG_MODULE, les donnees CTL / ADR / WDATA
#    etant stables au moins 35 TCK ; STATUS resynchronise dans le TAP, RDATA lue
#    stable (S8_JTAG_TAP.vhd) ;
#  - clk_ext : horloge virtuelle des E/S synchrones (xSPI), de latence de source
#    LAT_EXT : le repere des echanges avec les memoires, a peu pres l'arrivee de
#    l'horloge aux bascules du SoC (5 ns comme LAT_SOMMET de tahx_1.sdc ; avant la
#    CTS, clk porte la meme latence ideale).
#
# E/S
#  - xSPI (DQ, DQS, SCLK, CS#) : entrees et sorties a IO_FRAC de la periode depuis
#    clk_ext. SCLK = CLK / 2 sort d'une bascule comme les donnees : un vrai budget
#    xSPI (horloge generee sur SCLK, temps de sortie et de prise des memoires, plots
#    a 5 pF) reste a faire avec les modeles des plots (ARCHI § 4.4) ;
#  - entrees asynchrones resynchronisees par deux bascules : RESET, UART_RX, GPIO, SCL,
#    SDA -> faux chemins depuis le plot ;
#  - SCLK : horloge des memoires, sortie d'une bascule du front DESCENDANT de CLK
#    (centree sur les donnees, qui changent au front montant) : pas une donnee pour
#    clk_ext, faux chemin ; ce qui compte, DQ / CS# par rapport a SCLK, est le budget
#    d'E/S xSPI a faire (horloge generee) ;
#  - maintien des sorties xSPI : DQ / CS# changent une demi-periode de CLK (13,75 ns)
#    avant ou apres chaque front de SCLK ; le maintien compte depuis clk_ext (5 ns)
#    n'a pas de sens au coin rapide (STA du 21 novembre : -0,05 a -0,22 ns) : faux
#    chemin de maintien, en attendant le budget d'E/S ;
#  - sorties lentes (UART_TX, GPIO, SCL, SDA, MEM_RESET#) : IO_FRAC depuis clk_ext
#    en setup, sans maintien (rien ne les echantillonne avec CLK ; -0,4 a -1,2 ns au
#    coin rapide le 21 novembre) ;
#  - JTAG : TMS, TDI a IO_FRAC de PERIODE_TCK depuis tck ; TDO (change au front
#    descendant de TCK) a IO_FRAC depuis tck.
#  - charge des plots : CHARGE_PLOT pF (5, une ou deux memoires et la carte).

proc tahx_env { nom defaut } {
   if { [info exists ::env($nom)] } { return $::env($nom) }
   return $defaut
}

set PERIODE     [tahx_env CLOCK_PERIOD 27.5]
set PERIODE_TCK 100.0
set IO_FRAC     0.3
set ENTREE_MIN  1.0
set LAT_EXT     5.0
set CHARGE_PLOT 5.0

create_clock -name clk -period $PERIODE [get_pins p_clk/p2c]
create_clock -name tck -period $PERIODE_TCK [get_pins p_tck/p2c]
create_clock -name clk_ext -period $PERIODE
set_clock_latency $LAT_EXT [get_clocks clk]
set_clock_latency -source $LAT_EXT [get_clocks clk_ext]
set_clock_groups -asynchronous -group [get_clocks {clk clk_ext}] -group [get_clocks tck]
set_clock_uncertainty -setup 0.5 [get_clocks {clk clk_ext tck}]
set_clock_uncertainty -hold  0.1 [get_clocks {clk clk_ext tck}]
set_clock_transition [tahx_env CLOCK_TRANSITION_CONSTRAINT 0.15] [get_clocks {clk tck}]

set_max_fanout [tahx_env MAX_FANOUT_CONSTRAINT 10] [current_design]
if { [info exists ::env(MAX_TRANSITION_CONSTRAINT)] } {
   set_max_transition $::env(MAX_TRANSITION_CONSTRAINT) [current_design]
}
set_load $CHARGE_PLOT [all_outputs]

proc ports { motifs } {
   set r [list]
   foreach m $motifs { foreach p [get_ports -quiet $m] { lappend r $p } }
   if { [llength $r] == 0 } { error "tahx_puce.sdc : aucun port pour $motifs" }
   return $r
}

set IO     [expr { $IO_FRAC * $PERIODE }]
set IO_TCK [expr { $IO_FRAC * $PERIODE_TCK }]

# xSPI : synchrones de clk
set xspi [ports {XA_* XB_*}]
set_input_delay  -max $IO         -clock clk_ext $xspi
set_input_delay  -min $ENTREE_MIN -clock clk_ext $xspi
set_output_delay -max $IO         -clock clk_ext $xspi
set_output_delay -min 0           -clock clk_ext $xspi
set_false_path -to [ports {XA_SCLK XB_SCLK}]
set xspi_s [list]
foreach p [all_outputs] {
   if { [string match {X[AB]_*} [get_full_name $p]] } { lappend xspi_s $p }
}
set_false_path -hold -to $xspi_s

# sorties lentes
set lentes [ports {UART_TX GPIO* SCL SDA MEM_RESET_A_N MEM_RESET_B_N}]
set_output_delay -max $IO -clock clk_ext $lentes
set_output_delay -min 0   -clock clk_ext $lentes
set_false_path -hold -to $lentes

# entrees asynchrones (deux bascules de resynchronisation derriere chaque plot)
set async [ports {RESET UART_RX GPIO* SCL SDA}]
set_input_delay 0 -clock clk_ext $async
set_false_path -from $async

# JTAG
set_input_delay  -max $IO_TCK -clock tck [ports {TMS TDI}]
set_input_delay  -min 0       -clock tck [ports {TMS TDI}]
set_output_delay -max $IO_TCK -clock tck [ports {TDO}]
set_output_delay -min 0       -clock tck [ports {TDO}]
