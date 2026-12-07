# SPDX-FileCopyrightText: 2026 VINCENT MORIN, UBO
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Etape TAHX.ReparerHorloge (librelane_plugin_tahx), inseree apres OpenROAD.CTS.
# cts.tcl de LibreLane : clock_tree_synthesis, repair_clock_nets, PUIS legalisation ;
# les tampons de repair_clock_nets poses en travers des macros sont repousses au bord
# (jusqu'a 940 um) et les fils d'horloge restent longs (passation § 5.18). Ici :
# repair_clock_nets sur les positions legalisees, puis legalisation, TAHX_HORLOGE_TOURS
# fois ; a chaque tour, les nets de l'arbre plus longs que TAHX_HORLOGE_FIL_MAX
# (demi-perimetre des broches) et la position de la racine des registres.
source $::env(SCRIPTS_DIR)/openroad/common/io.tcl
source $::env(SCRIPTS_DIR)/openroad/common/resizer.tcl

read_current_odb

source $::env(SCRIPTS_DIR)/openroad/common/set_rc.tcl
set_propagated_clock [all_clocks]

# centre d'une broche (um) ; a defaut, origine de son instance
proc tahx_centre {it} {
    set u [$::block getDbUnitsPerMicron]
    if { ![catch {
        set r [$it getBBox]
        list [$r xMin] [$r yMin] [$r xMax] [$r yMax]
    } b] } {
        lassign $b x0 y0 x1 y1
        if { $x1 > $x0 || $y1 > $y0 } {
            return [list [expr {($x0 + $x1) / 2.0 / $u}] [expr {($y0 + $y1) / 2.0 / $u}]]
        }
    }
    lassign [[$it getInst] getLocation] x y
    return [list [expr {$x / double($u)}] [expr {$y / double($u)}]]
}

# sortie d'un tampon ou inverseur (une entree, une sortie, ni bascule ni macro), sinon ""
proc tahx_sortie_tampon {inst} {
    set m [$inst getMaster]
    if { [$m isBlock] || [$m isPad] } { return "" }
    set n [string tolower [$m getName]]
    if { [regexp {df|dl|latch} $n] && ![string match *dlygate* $n] } { return "" }
    set ent 0
    set sor {}
    foreach t [$inst getITerms] {
        set s [$t getSigType]
        if { $s eq "POWER" || $s eq "GROUND" } { continue }
        if { [$t isOutputSignal] } {
            lappend sor $t
        } elseif { [$t isInputSignal] } {
            incr ent
        }
    }
    if { $ent == 1 && [llength $sor] == 1 } { return [lindex $sor 0] }
    return ""
}

# nets de l'arbre d'horloge, depuis la sortie du plot d'horloge (CLOCK_NET)
proc tahx_nets_horloge {} {
    set it [$::block findITerm $::env(CLOCK_NET)]
    if { $it eq "NULL" || $it eq "" } { return {} }
    set a_voir [list [$it getNet]]
    set vus [dict create]
    set res {}
    while { [llength $a_voir] } {
        set net [lindex $a_voir 0]
        set a_voir [lrange $a_voir 1 end]
        if { $net eq "NULL" || $net eq "" } { continue }
        set nom [$net getName]
        if { [dict exists $vus $nom] } { continue }
        dict set vus $nom 1
        lappend res $net
        foreach t [$net getITerms] {
            if { ![$t isInputSignal] } { continue }
            set s [tahx_sortie_tampon [$t getInst]]
            if { $s ne "" } { lappend a_voir [$s getNet] }
        }
    }
    return $res
}

proc tahx_rapport {titre} {
    if { [catch {
        set lim $::env(TAHX_HORLOGE_FIL_MAX)
        set nb 0
        set longs {}
        foreach net [tahx_nets_horloge] {
            incr nb
            set xs {}
            set ys {}
            foreach t [$net getITerms] {
                lassign [tahx_centre $t] x y
                lappend xs $x
                lappend ys $y
            }
            if { [llength $xs] < 2 } { continue }
            set xs [lsort -real $xs]
            set ys [lsort -real $ys]
            set dp [expr {[lindex $xs end] - [lindex $xs 0] + [lindex $ys end] - [lindex $ys 0]}]
            if { $dp > $lim } { lappend longs [list $dp [$net getName]] }
        }
        set longs [lsort -real -decreasing -index 0 $longs]
        puts "\[INFO\] TAHX $titre : $nb nets d'horloge, [llength $longs] de plus de $lim um (demi-perimetre)"
        foreach l [lrange $longs 0 9] {
            puts [format "\[INFO\] TAHX      %6.0f um  %s" [lindex $l 0] [lindex $l 1]]
        }
        set r [$::block findInst clkbuf_regs_0_clk]
        if { $r ne "NULL" && $r ne "" } {
            set u [$::block getDbUnitsPerMicron]
            lassign [$r getLocation] x y
            puts [format "\[INFO\] TAHX      racine des registres clkbuf_regs_0_clk en (%.0f ; %.0f)" \
                [expr {$x / double($u)}] [expr {$y / double($u)}]]
        }
    } err] } {
        puts "\[INFO\] TAHX $titre : rapport impossible ($err)"
    }
}

set fil $::env(TAHX_HORLOGE_FIL_MAX)
tahx_rapport "avant"
for { set i 1 } { $i <= $::env(TAHX_HORLOGE_TOURS) } { incr i } {
    estimate_parasitics -placement
    puts "\[INFO\] TAHX tour $i : repair_clock_nets -max_wire_length $fil"
    repair_clock_nets -max_wire_length $fil
    source $::env(SCRIPTS_DIR)/openroad/common/dpl.tcl
    tahx_rapport "apres le tour $i"
}

estimate_parasitics -placement
write_views
