source config.tcl
read_libs tt 1
read_verilog $out/chip_top.v
link_design chip_top
read_sdc constraints/soc.sdc

initialize_floorplan -die_area [list 0 0 $die_w $die_h] -core_area $core -site GF018hv5v_mcu_sc7

set f [open $pdk/libs.tech/librelane/$scl/tracks.info]
foreach line [split [string trim [read $f]] \n] {
  lassign $line layer dir offset pitch
  set t($layer,$dir) [list $offset $pitch]
}
close $f
foreach layer {Metal1 Metal2 Metal3 Metal4 Metal5} {
  lassign $t($layer,X) xo xp
  lassign $t($layer,Y) yo yp
  make_tracks $layer -x_offset $xo -x_pitch $xp -y_offset $yo -y_pitch $yp
}

# one supply: fd_io joins VDD to DVDD and VSS to DVSS; the cells' wells go with their supplies
add_global_connection -net DVDD -pin_pattern {^(VDD|DVDD|VNW)$} -power
add_global_connection -net DVSS -pin_pattern {^(VSS|DVSS|VPW)$} -ground
source floorplan/padring.tcl
global_connect

# wafer.space ID cells at the template's locations
foreach {name x y orient} [list qrcode_id 26 26 R0 shuttle_id 26 175.6 R270 project_id 175.6 26 R0 \
                                marker [expr {$die_w - 281}] [expr {$die_h - 281}] R0] {
  place_inst -name $name -cell gf180mcu_ws_ip__$name -location [list $x $y] -orientation $orient -status FIRM
}

# SRAMs in two rows of four byte lanes, centred in the south half of the core, signal pins facing the band
# between the rows: I-cache below (mirrored), program SRAM above
set w [ord::dbu_to_microns [[[ord::get_db] findMaster $sram] getWidth]]
set h [ord::dbu_to_microns [[[ord::get_db] findMaster $sram] getHeight]]
set band 500
lassign $core cx0 cy0 cx1
set x0 [expr {($cx0 + $cx1 - 4 * $w - 3 * $macro_channel) / 2.0}]
set y0 [expr {$cy0 + $macro_channel}]
foreach i [[ord::get_db_block] getInsts] {
  if {[[$i getMaster] getName] ne $sram} continue
  regexp {u_(sram|icache)_mem_lane(\d)} [$i getName] -> mem lane
  set x [expr {$x0 + $lane * ($w + $macro_channel)}]
  if {$mem eq "icache"} {
    place_macro -macro_name [$i getName] -orientation MX -location [list $x $y0]
  } else {
    place_macro -macro_name [$i getName] -orientation R0 -location [list $x [expr {$y0 + $h + $band}]]
  }
}

tapcell -distance 20 -tapcell_master ${scl}__filltie -endcap_master ${scl}__endcap -halo_width_x 10 -halo_width_y 10
global_connect
source floorplan/pdn.tcl

report_design_area
write_db $out/floorplan.odb
