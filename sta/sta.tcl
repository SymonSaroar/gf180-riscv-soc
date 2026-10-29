# Signoff STA in OpenSTA on the routed netlist with OpenRCX parasitics, one corner per run: tt (nominal RC),
# ss and ssc (125 C and -40 C, max RC, 20 MHz), ff and ffh (-40 C and 125 C, min RC).
set pdk $::env(PDK_ROOT)/$::env(PDK)
set scl $::env(SCL)
set out $::env(OUT)
set rep $::env(REP)
set corner $::env(CORNER)
array set pvt     {tt tt_025C_3v30 ss ss_125C_3v00 ssc ss_n40C_3v00 ff ff_n40C_3v60 ffh ff_125C_3v60}
array set pad_pvt {tt tt_025C_3v30 ss ss_125C_2v97 ssc ss_125C_2v97 ff ff_n40C_3v63 ffh ff_125C_3v63}
array set rc      {tt nom ss max ssc max ff min ffh min}

read_liberty $pdk/libs.ref/$scl/lib/${scl}__$pvt($corner).lib
read_liberty $pdk/libs.ref/gf180mcu_fd_ip_sram/lib/gf180mcu_fd_ip_sram__sram512x8m8wm1__$pvt($corner).lib
read_liberty $pdk/libs.ref/gf180mcu_fd_io/lib/gf180mcu_fd_io__$pad_pvt($corner).lib
read_verilog $out/chip_top.final.v
link_design chip_top
source constraints/corner.tcl
read_corner_sdc $corner $out
set_propagated_clock [all_clocks]
read_spef $out/chip_top.$rc($corner).spef

set tag [expr {$corner eq "tt" ? "sta" : "sta_$corner"}]
report_checks -path_delay max -group_path_count 10 -fields {slew cap fanout} > $rep/$tag.setup.rpt
report_checks -path_delay min -group_path_count 10 > $rep/$tag.hold.rpt
report_check_types -max_slew -max_capacitance -max_fanout -violators > $rep/$tag.drv.rpt
if {$corner eq "tt"} {
  # pad cell power listed after the design total
  report_power > $rep/power.rpt
  report_power -instances [get_cells -filter "ref_name =~ gf180mcu_fd_io__*" *] >> $rep/power.rpt
  report_checks -path_delay max -from [get_clocks clk] -to [get_clocks mclk] -group_path_count 5 > $rep/cdc.rpt
  report_checks -path_delay max -from [get_clocks mclk] -to [get_clocks clk] -group_path_count 5 >> $rep/cdc.rpt
}
write_sdf -digits 4 $out/chip_top[expr {$corner eq "tt" ? "" : "_$corner"}].sdf

set f [open $rep/$tag.summary w]
foreach {k v} [list wns [sta::worst_slack_cmd max] tns [sta::total_negative_slack_cmd max] \
                   whs [sta::worst_slack_cmd min] ths [sta::total_negative_slack_cmd min]] {
  puts $f [format "%s %.3f" $k [expr {$v * 1e9}]]
}
puts $f "viol_endpoints [sta::endpoint_violation_count max]"
puts $f "hold_viol_endpoints [sta::endpoint_violation_count min]"
# per clock domain; the SPI pins count toward clk and the SDRAM pins toward mclk
foreach {name groups} {clk {clk spi_clk} mclk {mclk sdram_clk}} {
  set ws ""
  foreach g $groups {
    set p [lindex [find_timing_paths -path_group $g -path_delay max -group_path_count 1] 0]
    if {$p ne "" && ($ws eq "" || [get_property $p slack] < $ws)} { set ws [get_property $p slack] }
  }
  if {$ws eq ""} continue
  set period [get_property [get_clocks $name] period]
  puts $f [format "wns_%s %.3f" $name $ws]
  puts $f [format "fmax%s_mhz %.1f" [expr {$name eq "clk" ? "" : "_$name"}] [expr {1e3 / ($period - $ws)}]]
}
close $f
