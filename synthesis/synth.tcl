yosys -import
proc read_file {f} { set h [open $f]; set d [read $h]; close $h; return $d }
set pdk  $::env(PDK_ROOT)/$::env(PDK)
set scl  $::env(SCL)
set lib  $pdk/libs.ref/$scl/lib/${scl}__tt_025C_3v30.lib
set sram $pdk/libs.ref/gf180mcu_fd_ip_sram/lib/gf180mcu_fd_ip_sram__sram512x8m8wm1__tt_025C_3v30.lib
set io   $pdk/libs.ref/gf180mcu_fd_io/verilog/gf180mcu_fd_io__blackbox.v
set top  $::env(TOP)
set out  $::env(OUT)
set rep  $::env(REP)

regexp {\-period\s+([0-9.]+)} [read_file constraints/soc.sdc] -> period
set dont_use {}
foreach c [split [string trim [read_file $pdk/libs.tech/librelane/$scl/synth_exclude.cells]]] {
  lappend dont_use -dont_use $c
}

read_liberty -lib $lib
read_liberty -lib $sram
read_verilog -lib $io
read_verilog {*}[glob rtl/*.v]
# flat names joined with '_', so no netlist or SDF name needs escaping
synth -top $top -run :coarse
yosys proc
flatten -separator _
# Booth multipliers, Kogge-Stone carry for adders and comparators
synth -top $top -booth -run coarse:fine
techmap -map +/techmap.v -map +/choices/kogge-stone.v
synth -top $top -run fine:
dfflibmap -liberty $lib {*}$dont_use
abc -D [expr {$period * 1000}] -liberty $lib {*}$dont_use
setundef -zero
hilomap -singleton -hicell ${scl}__tieh Z -locell ${scl}__tiel ZN
splitnets
opt_clean -purge
tee -o $rep/synth_stat.txt stat -liberty $lib -liberty $sram
write_verilog -noattr -noexpr -nohex -nodec $out/$top.v
