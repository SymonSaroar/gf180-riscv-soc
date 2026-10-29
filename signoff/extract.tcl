# Magic: LVS extraction from the DEF. Standard cells come from their GDS; SRAMs, pads and ID cells are LEF abstracts.
set pdk $::env(PDK_ROOT)/$::env(PDK)
set scl $::env(SCL)
set out $::env(OUT)

drc off
gds readonly true
gds rescale false
gds read $pdk/libs.ref/$scl/gds/$scl.gds
lef read $pdk/libs.ref/$scl/techlef/${scl}__nom.tlef
lef read $pdk/libs.ref/gf180mcu_fd_ip_sram/lef/gf180mcu_fd_ip_sram__sram512x8m8wm1.lef
foreach f [glob $pdk/libs.ref/gf180mcu_fd_io/lef/gf180mcu_fd_io__*.lef ip/*/lef/*.lef] { lef read $f }
def read $out/chip_top.def
load chip_top
select top cell

cd $out
extract no all
extract do local
# several supply pads share one net
extract unique notopports
extract all
ext2spice lvs
ext2spice -o chip_top.lvs.spice chip_top
quit -noprompt
