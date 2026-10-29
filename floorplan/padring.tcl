# Pad ring at the wafer.space 1x1 bond pad positions: fd_io pads spread evenly between the corners on each side,
# spacing rounded down to 1 um, fillers in the gaps (the placement of LibreLane's default pad configuration).
# Signal pads are netlist instances p_<name>_p; DVDD and DVSS pads are created here.
set row(south) {clk rst_n spi_cs_n spi_sclk spi_mosi spi_miso uart_tx uart_rx DVSS
                gpio0 gpio1 gpio2 gpio3 gpio4 gpio5 gpio6 gpio7}
set row(east)  {DVDD DVSS sdram_dq0 sdram_dq1 sdram_dq2 sdram_dq3 sdram_dq4 sdram_dq5 DVDD DVSS sdram_dq6 sdram_dq7
                sdram_dqm0 sdram_we_n sdram_cas_n sdram_ras_n DVSS DVDD DVSS DVDD}
set row(north) {sdram_a12 sdram_a11 sdram_a9 sdram_a8 sdram_a7 sdram_a6 sdram_a5 sdram_a4 DVSS
                sdram_a3 sdram_a2 sdram_a1 sdram_a0 sdram_a10 sdram_ba1 sdram_ba0 sdram_cs_n}
set row(west)  {DVDD DVSS DVDD DVSS sdram_dq15 sdram_dq14 sdram_dq13 sdram_dq12 sdram_dq11 sdram_dq10 DVDD DVSS
                sdram_dq9 sdram_dq8 sdram_dqm1 mclk DVDD DVSS sdram_clk sdram_cke}

set edge   26
set corner 355
make_io_sites -horizontal_site GF_IO_Site -vertical_site GF_IO_Site -corner_site GF_COR_Site -offset $edge

set block [ord::get_db_block]
set n(DVDD) 0
set n(DVSS) 0
foreach side {south east north west} len [list $die_w $die_h $die_w $die_h] {
  set names {}
  set width 0
  foreach p $row($side) {
    if {$p in {DVDD DVSS}} {
      set name p_[string tolower $p]$n($p)
      incr n($p)
      set master [[ord::get_db] findMaster gf180mcu_fd_io__[string tolower $p]]
    } else {
      set name p_${p}_p
      set master [[$block findInst $name] getMaster]
    }
    lappend names [list $name [$master getName]]
    set width [expr {$width + [ord::dbu_to_microns [$master getWidth]]}]
  }
  set fill [expr {$len - 2 * ($edge + $corner) - $width}]
  set gap  [expr {floor($fill / ([llength $names] + 1))}]
  set pos  [expr {$edge + $corner + ($fill - $gap * ([llength $names] - 1)) / 2.0}]
  foreach np $names {
    lassign $np name master
    place_pad -row IO_[string toupper $side] -location $pos -master $master $name
    set pos [expr {$pos + $gap + [ord::dbu_to_microns [[[ord::get_db] findMaster $master] getWidth]]}]
  }
}

place_corners gf180mcu_fd_io__cor
foreach side {NORTH SOUTH WEST EAST} {
  place_io_fill -row IO_$side gf180mcu_fd_io__fill10 gf180mcu_fd_io__fill5 gf180mcu_fd_io__fill1 gf180mcu_fd_io__fillnc
}
connect_by_abutment
foreach side {south east north west} {
  foreach p $row($side) {
    if {$p ni {DVDD DVSS}} { place_io_terminals p_${p}_p/PAD }
  }
}
remove_io_rows
