source config.tcl
load place

# roots traced from the SDC clocks through the clock pads, so the SRAM and register trees get balanced latencies
clock_tree_synthesis -root_buf ${scl}__clkbuf_16 \
  -buf_list [list ${scl}__clkbuf_8 ${scl}__clkbuf_4 ${scl}__clkbuf_2] -sink_clustering_enable
set_propagated_clock [all_clocks]
estimate_parasitics -placement
repair_clock_nets
estimate_parasitics -placement
repair_timing -setup
# hold margin at tt covers the fast corners until the per-corner repair after global routing
repair_hold 0.3
detailed_placement
check_placement -verbose

report_clock_skew > $rep/cts.skew.rpt
report_stage cts
write_db $out/cts.odb
