# Timing repair at a fast corner (hold) or a slow corner (setup) on global routes, in a session of its own as in
# signoff STA: one session with several corners gives the clocks forwarded through the pads one latency.
source config.tcl
set corner $::env(CORNER)
load grt $corner
set_propagated_clock [all_clocks]

set_routing_layers -signal Metal2-Metal5 -clock Metal2-Metal5
global_route
estimate_parasitics -global_routing
if {$corner in {ff ffh}} {
  repair_hold 0.1
} else {
  repair_timing -setup -setup_margin 4.0
}
write_db $out/grt.odb
