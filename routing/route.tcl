source config.tcl
load grt
set_propagated_clock [all_clocks]

set_routing_layers -signal Metal2-Metal5 -clock Metal2-Metal5
global_route
estimate_parasitics -global_routing
# slew and load once more on the gates timing repair cloned or resized, with margin
repair_design -slew_margin 50 -cap_margin 10
global_route -start_incremental
detailed_placement
global_route -end_incremental -congestion_report_file $rep/congestion.rpt
estimate_parasitics -global_routing
report_stage grt
repair_antennas ${scl}__antenna
detailed_route -output_drc $rep/route_drc.rpt -droute_end_iter 64 -verbose 1
# antenna repair on the detailed routes; only changed nets are rerouted
for {set i 0} {$i < 4 && [check_antennas] > 0} {incr i} {
  repair_antennas ${scl}__antenna
  detailed_route -output_drc $rep/route_drc.rpt -droute_end_iter 64 -verbose 1
}
write_db $out/droute.odb
