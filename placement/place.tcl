source config.tcl
load floorplan

# the bond pad nets stay as they are
set_dont_touch [get_nets -of_objects [get_pins */PAD]]

# the cell that drives an output pad starts at the core edge next to its pad and stays there through global
# placement, so pad paths and the clocks forwarded with them run short
set block [ord::get_db_block]
set core [$block getCoreArea]
set site [[lindex [$block getRows] 0] getSite]
set sw [$site getWidth]
set sh [$site getHeight]
set m [ord::microns_to_dbu 5]
set held {}
foreach pad [$block getInsts] {
  if {[[$pad getMaster] getName] ne "gf180mcu_fd_io__bi_24t"} continue
  set net [[$pad findITerm A] getNet]
  if {$net eq "NULL"} continue
  foreach it [$net getITerms] {
    set drv [$it getInst]
    if {[$it getIoType] ne "OUTPUT" || [$drv getName] eq [$pad getName] ||
        [string match *__tie* [[$drv getMaster] getName]] || [$drv getPlacementStatus] eq "FIRM"} continue
    set b [$pad getBBox]
    set w [[$drv getMaster] getWidth]
    set x [expr {min(max(([$b xMin] + [$b xMax]) / 2, [$core xMin] + $m), [$core xMax] - $m - $w)}]
    set y [expr {min(max(([$b yMin] + [$b yMax]) / 2, [$core yMin] + $m), [$core yMax] - $m - $sh)}]
    set x [expr {[$core xMin] + ($x - [$core xMin]) / $sw * $sw}]
    set y [expr {[$core yMin] + ($y - [$core yMin]) / $sh * $sh}]
    $drv setLocation $x $y
    $drv setPlacementStatus FIRM
    lappend held $drv
  }
}
global_placement -density $place_density -pad_left $gpl_pad -pad_right $gpl_pad
foreach drv $held { $drv setPlacementStatus PLACED }
# a tie cell next to every constant pin
repair_tie_fanout ${scl}__tiel/ZN
repair_tie_fanout ${scl}__tieh/Z

estimate_parasitics -placement
repair_design -slew_margin 50 -cap_margin 10
detailed_placement
check_placement -verbose

report_stage place
write_db $out/place.odb
