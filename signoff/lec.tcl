# Equivalence of the synthesized and the routed netlist. Flops, SRAMs and pads are cut points matched by
# instance name; ABC proves the combinational miter that is left.
yosys -import
set pdk $::env(PDK_ROOT)/$::env(PDK)
set scl $::env(SCL)
set out $::env(OUT)

read_liberty -lib $pdk/libs.ref/gf180mcu_fd_io/lib/gf180mcu_fd_io__tt_025C_3v30.lib
read_liberty -lib $pdk/libs.ref/gf180mcu_fd_ip_sram/lib/gf180mcu_fd_ip_sram__sram512x8m8wm1__tt_025C_3v30.lib
read_liberty -ignore_miss_func $pdk/libs.ref/$scl/lib/${scl}__tt_025C_3v30.lib
blackbox ${scl}__dff*
read_verilog $out/chip_top.v
yosys rename chip_top gold
read_verilog $out/chip_top.final.v
yosys rename chip_top gate
# no logic in these: antenna diodes
delete t:${scl}__antenna
hierarchy -check
flatten gold gate
set cut {}
foreach m {gold gate} {
  foreach t [list gf180mcu_fd_ip_sram__* gf180mcu_fd_io__* ${scl}__dff*] { lappend cut $m/t:$t }
}
expose -evert {*}$cut
setundef -undriven -expose gold gate
miter -equiv -flatten gold gate miter
hierarchy -top miter
techmap
opt_clean
aigmap
write_aiger $out/lec.aig
