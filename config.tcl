# Shared settings for the OpenROAD stages.
set pdk      $::env(PDK_ROOT)/$::env(PDK)
set scl      $::env(SCL)
set sc       $pdk/libs.ref/$scl
set sm       $pdk/libs.ref/gf180mcu_fd_ip_sram
set sram     gf180mcu_fd_ip_sram__sram512x8m8wm1
set io       $pdk/libs.ref/gf180mcu_fd_io
set tech_lef $sc/techlef/${scl}__nom.tlef
set out      $::env(OUT)
set rep      $::env(REP)

# floorplan: the wafer.space 1x1 slot; pads 26 um in from the die edge, the core inside the pads and the power ring
set die_w    3932
set die_h    5122
set core     {442 442 3490 4680}
set macro_channel 40

# wire RC per layer from the PDK (OpenROAD gf180 fit), kohm/um and pF/um; resistance and capacitance of the max and min
# OpenRCX extractions relative to nominal, summed over the routed nets
array set layer_rc {
  Metal2 {2.25636e-4 1.35357e-4} Metal3 {2.25636e-4 1.46141e-4}
  Metal4 {2.25636e-4 1.50688e-4} Metal5 {5.85545e-5 1.55595e-4}
}
array set rc_scale {tt {1.0 1.0} ss {1.282 1.141} ssc {1.282 1.141} ff {0.853 0.883} ffh {0.853 0.883}}

# corners: cells and SRAM, pads (the pad library has no cold slow corner)
array set pvt     {tt tt_025C_3v30 ss ss_125C_3v00 ssc ss_n40C_3v00 ff ff_n40C_3v60 ffh ff_125C_3v60}
array set pad_pvt {tt tt_025C_3v30 ss ss_125C_2v97 ssc ss_125C_2v97 ff ff_n40C_3v63 ffh ff_125C_3v63}
source constraints/corner.tcl

# placement
set place_density 0.5
set gpl_pad 2
set dpl_pad 1

# pad sites for the fd_io cells (the PDK's LEFs reference them without defining them), only before a floorplan exists
proc read_libs {{corner tt} {pad_sites 0}} {
  global sc scl sm sram io tech_lef pvt pad_pvt
  read_lef $tech_lef
  if {$pad_sites} {
    make_fake_io_site -name GF_IO_Site -width 0.1 -height 355
    make_fake_io_site -name GF_COR_Site -width 355 -height 355
  }
  read_lef $sc/lef/$scl.lef
  read_lef $sm/lef/$sram.lef
  foreach f [glob $io/lef/gf180mcu_fd_io__*.lef] { read_lef $f }
  foreach f [glob ip/*/lef/*.lef] { read_lef $f }
  read_liberty $sc/lib/${scl}__$pvt($corner).lib
  read_liberty $sm/lib/${sram}__$pvt($corner).lib
  read_liberty $io/lib/gf180mcu_fd_io__$pad_pvt($corner).lib
}

proc set_rc {corner} {
  lassign $::rc_scale($corner) rs cs
  foreach {name rc} [array get ::layer_rc] {
    lassign $rc r c
    set_layer_rc -layer $name -resistance [expr {$r * $rs}] -capacitance [expr {$c * $cs}]
  }
  set_wire_rc -signal -layers {Metal2 Metal3 Metal4}
  set_wire_rc -clock -layers {Metal2 Metal3 Metal4}
}

proc load {stage {corner tt}} {
  global out pdk scl
  read_libs $corner
  read_db $out/$stage.odb
  read_corner_sdc $corner $out
  set_placement_padding -global -left $::dpl_pad -right $::dpl_pad
  set_rc $corner
  set dont_use {}
  foreach f {synth_exclude.cells pnr_exclude.cells} {
    set h [open $pdk/libs.tech/librelane/$scl/$f]
    lappend dont_use {*}[split [string trim [read $h]]]
    close $h
  }
  # delay cells only for hold
  set_dont_use [concat $dont_use *__dly*]
}

proc repair_hold {margin} {
  unset_dont_use *__dly*
  repair_timing -hold -hold_margin $margin
  set_dont_use *__dly*
}

proc report_stage {stage} {
  global rep
  if {$stage ne "grt"} { estimate_parasitics -placement }
  report_checks -path_delay max -fields {slew cap fanout} -format full_clock_expanded > $rep/$stage.setup.rpt
  report_checks -path_delay min > $rep/$stage.hold.rpt
  set f [open $rep/$stage.summary w]
  foreach {k v} [list wns [sta::worst_slack_cmd max] tns [sta::total_negative_slack_cmd max] \
                     whs [sta::worst_slack_cmd min]] {
    puts $f [format "%s %.3f" $k [expr {$v * 1e9}]]
  }
  close $f
  report_design_area
}
