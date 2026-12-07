# tahx_puce_xspi.sdc : tahx_puce.sdc avec le budget d'E/S xSPI (budget_xspi.py sdc).
# Ne pas modifier a la main : changer memoires.json et regenerer.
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

# xSPI : budget d'E/S (horloge generee sur SCLK)
# Genere par budget_xspi/budget_xspi.py le 2026-12-06 depuis budget_xspi/memoires.json.
# SCLK : horloge generee sur le port, CLK / 2 depuis les fronts descendants (bascule
# sclk_f du PHY, octal DTR) ; sa latence (arbre, bascule, plot sous sa charge) est
# calculee par la STA. DQ, DQS, CS# : contraints par rapport aux deux fronts de SCLK
# avec les temps des memoires et de la carte ; entrees prises par clk.
# Le mode SPI 1S du demarrage (SCLK par sclk_s, CLK / 4) n'est pas couvert ici.
# Groupes de chemins : xspi_<P>_sorties, xspi_<P>_entrees_desc (SAMPLE = 1),
# xspi_<P>_entrees_mont (SAMPLE = 0 ; SAMPLE = 2 : un cycle de plus).
set xspi_horloges [list]
# carte : tampon sur SCLK oui (1.0 a 4.0 ns), pistes 0.05 a 0.5 ns, 2.0 pF
# port A : CS0 IS25LX512M, CS1 IS66WVO32M8BLL
create_generated_clock -name sclk_A -source [get_pins p_clk/p2c] -edges {2 4 6} [get_ports XA_SCLK]
lappend xspi_horloges sclk_A
set_load 6.00 [get_ports XA_SCLK]
set_load 14.00 [ports {XA_DQ? XA_DQS}]
set_load 11.00 [get_ports XA_CS0_N]
set_load 6.50 [get_ports XA_CS1_N]
set dq_A [ports {XA_DQ? XA_DQS}]
set cs_A [ports {XA_CS?_N}]
set_output_delay -clock sclk_A -max 0.150 $dq_A
set_output_delay -clock sclk_A -min -5.150 $dq_A
set_output_delay -clock sclk_A -clock_fall -max 0.150 -add_delay $dq_A
set_output_delay -clock sclk_A -clock_fall -min -5.150 -add_delay $dq_A
set_output_delay -clock sclk_A -max 6.200 $cs_A
set_output_delay -clock sclk_A -min -6.450 $cs_A
set_output_delay -clock sclk_A -clock_fall -max 6.200 -add_delay $cs_A
set_output_delay -clock sclk_A -clock_fall -min -6.450 -add_delay $cs_A
set_input_delay -clock sclk_A -max 11.500 $dq_A
set_input_delay -clock sclk_A -min 2.100 $dq_A
set_input_delay -clock sclk_A -clock_fall -max 11.500 -add_delay $dq_A
set_input_delay -clock sclk_A -clock_fall -min 2.100 -add_delay $dq_A
group_path -name xspi_A_sorties -to [concat $dq_A $cs_A]
group_path -name xspi_A_entrees_desc -from $dq_A -fall_to [get_clocks clk]
group_path -name xspi_A_entrees_mont -from $dq_A -rise_to [get_clocks clk]
# port B : CS0 IS66WVO32M8BLL
create_generated_clock -name sclk_B -source [get_pins p_clk/p2c] -edges {2 4 6} [get_ports XB_SCLK]
lappend xspi_horloges sclk_B
set_load 6.00 [get_ports XB_SCLK]
set_load 6.00 [ports {XB_DQ? XB_DQS}]
set_load 6.50 [get_ports XB_CS0_N]
set dq_B [ports {XB_DQ? XB_DQS}]
set cs_B [ports {XB_CS?_N}]
set_output_delay -clock sclk_B -max 0.050 $dq_B
set_output_delay -clock sclk_B -min -5.050 $dq_B
set_output_delay -clock sclk_B -clock_fall -max 0.050 -add_delay $dq_B
set_output_delay -clock sclk_B -clock_fall -min -5.050 -add_delay $dq_B
set_output_delay -clock sclk_B -max 2.450 $cs_B
set_output_delay -clock sclk_B -min -6.450 $cs_B
set_output_delay -clock sclk_B -clock_fall -max 2.450 -add_delay $cs_B
set_output_delay -clock sclk_B -clock_fall -min -6.450 -add_delay $cs_B
set_input_delay -clock sclk_B -max 11.500 $dq_B
set_input_delay -clock sclk_B -min 2.100 $dq_B
set_input_delay -clock sclk_B -clock_fall -max 11.500 -add_delay $dq_B
set_input_delay -clock sclk_B -clock_fall -min 2.100 -add_delay $dq_B
group_path -name xspi_B_sorties -to [concat $dq_B $cs_B]
group_path -name xspi_B_entrees_desc -from $dq_B -fall_to [get_clocks clk]
group_path -name xspi_B_entrees_mont -from $dq_B -rise_to [get_clocks clk]
if { [llength $xspi_horloges] > 0 } {
   set_clock_uncertainty -setup 0.5 [get_clocks $xspi_horloges]
   set_clock_uncertainty -hold  0.1 [get_clocks $xspi_horloges]
   set_clock_groups -asynchronous -group [get_clocks $xspi_horloges] -group [get_clocks tck]
}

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
