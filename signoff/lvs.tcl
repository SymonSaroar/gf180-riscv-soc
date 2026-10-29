# Netgen: layout netlist vs. powered Verilog netlist; SRAMs, pads and ID cells compare as black boxes
set pdk $::env(PDK_ROOT)/$::env(PDK)
set scl $::env(SCL)
set out $::env(OUT)
set rep $::env(REP)

set lay [readnet spice $out/chip_top.lvs.spice]
set sch [readnet spice $pdk/libs.ref/$scl/spice/$scl.spice]
readnet verilog $out/chip_top.pwr.v $sch
lvs "$lay chip_top" "$sch chip_top" $pdk/libs.tech/netgen/$::env(PDK)_setup.tcl $rep/lvs.rpt -blackbox
quit
