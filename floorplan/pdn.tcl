# Power grid from the wafer.space template: Metal1 rails, 5 um Metal4 and Metal5 straps at a 75 um pitch, a 25 um
# core ring on Metal4 and Metal3 tied to the pads on Metal2, and Metal4 straps over each SRAM, which blocks Metal1-3.
set_voltage_domain -name CORE -power DVDD -ground DVSS

define_pdn_grid -name core -starts_with POWER -voltage_domain CORE
add_pdn_stripe -grid core -layer Metal1 -width 0.6 -followpins
add_pdn_stripe -grid core -layer Metal4 -width 5 -pitch 75 -offset 16.32 -spacing 1 -starts_with POWER -extend_to_core_ring
add_pdn_stripe -grid core -layer Metal5 -width 5 -pitch 75 -offset 16.65 -spacing 1 -starts_with POWER -extend_to_core_ring
add_pdn_ring -grid core -layers {Metal4 Metal3} -widths {25 25} -spacings {1.7 1.7} -core_offset {6 6} \
  -connect_to_pads -connect_to_pad_layers Metal2
add_pdn_connect -grid core -layers {Metal1 Metal4}
add_pdn_connect -grid core -layers {Metal4 Metal5}
add_pdn_connect -grid core -layers {Metal3 Metal4}
add_pdn_connect -grid core -layers {Metal4 Metal2}
add_pdn_connect -grid core -layers {Metal3 Metal2}

define_pdn_grid -macro -cells $sram -name sram -starts_with POWER -halo {10 10}
add_pdn_connect -grid sram -layers {Metal4 Metal5}
add_pdn_connect -grid sram -layers {Metal4 Metal3}
add_pdn_stripe -grid sram -layer Metal4 -width 2.36 -offset 1.18 -spacing 0.28 -pitch 426.86 -starts_with GROUND \
  -number_of_straps 2
add_pdn_stripe -grid sram -layer Metal4 -width 4 -offset 65.93 -spacing 0.28 -pitch 50 -starts_with GROUND \
  -number_of_straps 7

pdngen
