# Core supply setup for IR drop.

# pads and data inputs carry no activity here; the clock pads still feed their trees
proc quiet_pads {} {
  set keep {}
  foreach p [all_inputs] {
    if {[get_full_name $p] ni [lmap q [all_inputs -no_clocks] {get_full_name $q}]} { lappend keep p_[get_full_name $p]_p/Y }
  }
  set pins {}
  foreach p [get_pins -of_objects [get_cells -filter "ref_name =~ gf180mcu_fd_io__*" *]] {
    if {[get_full_name $p] ni $keep} { lappend pins $p }
  }
  set_power_activity -input_ports [all_inputs -no_clocks] -density 0 -duty 0.5
  set_power_activity -pins $pins -density 0 -duty 0.5
}

# voltage sources on the Metal2 straps that tie the core ring to the supply pads
proc write_vsrc {net v file} {
  set block [ord::get_db_block]
  set c [$block getCoreArea]
  set f [open $file w]
  foreach sw [[$block findNet $net] getSWires] {
    foreach b [$sw getWires] {
      if {[$b isVia] || [[$b getTechLayer] getName] ne "Metal2"} continue
      if {[$b xMax] > [$c xMin] && [$b xMin] < [$c xMax] && [$b yMax] > [$c yMin] && [$b yMin] < [$c yMax]} continue
      set x [ord::dbu_to_microns [expr {([$b xMin] + [$b xMax]) / 2}]]
      set y [ord::dbu_to_microns [expr {([$b yMin] + [$b yMax]) / 2}]]
      puts $f "$x,$y,8,$v"
    }
  }
  close $f
}
