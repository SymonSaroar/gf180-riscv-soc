source config.tcl
load droute
set_propagated_clock [all_clocks]
set_routing_layers -signal Metal2-Metal5 -clock Metal2-Metal5

# a buffer in front of every gate the diodes did not fix
if {[check_antennas -report_file $rep/antenna.rpt] > 0} {
  set pins {}
  set f [open $rep/antenna.rpt]
  foreach line [split [read $f] \n] {
    if {[regexp {^\s+Pin:\s+(\S+)} $line -> pin]} continue
    if {[string match *VIOLATED* $line] && [lsearch $pins $pin] < 0} { lappend pins $pin }
  }
  close $f
  global_route -start_incremental
  foreach p $pins {
    lassign [split $p /] inst term
    lassign [[[[ord::get_db_block] findInst $inst] findITerm $term] getAvgXY] ok x y
    insert_buffer -buffer_cell ${scl}__buf_2 -load_pins $p \
      -buffer_name ant_buf_${inst}_$term -net_name ant_net_${inst}_$term \
      -location [list [ord::dbu_to_microns $x] [ord::dbu_to_microns $y]]
  }
  detailed_placement
  global_route -end_incremental
  detailed_route -output_drc $rep/route_drc.rpt -droute_end_iter 64 -verbose 1
  # diodes on the nets the reroute changed
  for {set i 0} {$i < 4 && [check_antennas] > 0} {incr i} {
    repair_antennas ${scl}__antenna
    detailed_route -output_drc $rep/route_drc.rpt -droute_end_iter 64 -verbose 1
  }
}
# decaps in the empty rows, fill cells for the rest
filler_placement [concat [lmap n {64 32 16 8 4} { set _ ${scl}__fillcap_$n }] \
                         [lmap n {64 32 16 8 4 2 1} { set _ ${scl}__fill_$n }]]
global_connect
check_antennas -report_file $rep/antenna.rpt

# placement blockages are not needed past placement and Magic cannot read soft ones
foreach b [[ord::get_db_block] getBlockages] { odb::dbBlockage_destroy $b }

write_db $out/route.odb
write_def $out/chip_top.def
# the timing netlist leaves out the supply pads, corners, pad fill, ID cells, and the fill, decap, tap and endcap cells
set no_timing {}
foreach lib [[ord::get_db] getLibs] {
  foreach m [$lib getMasters] {
    set n [$m getName]
    if {[regexp {^gf180mcu_fd_io__(dvdd|dvss|cor|fill|brk)} $n] || [string match gf180mcu_ws_ip__* $n] ||
        [regexp "^${scl}__(fill_|fillcap_|filltie|endcap)" $n]} {
      lappend no_timing $n
    }
  }
}
write_verilog -remove_cells $no_timing $out/chip_top.final.v
write_verilog -include_pwr_gnd $out/chip_top.pwr.v
