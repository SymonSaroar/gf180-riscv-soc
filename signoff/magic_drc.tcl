# Magic DRC on the final GDS as the wafer.space precheck runs it, with the same SRAM and I/O subcells flattened.
set out $::env(OUT)
set rep $::env(REP)
set flat {*_CDNS_* COMP_FILL COMP_fill_cell POLY2_FILL Poly2_fill_cell *$$* M1_N* M1_P* M2_M1* M3_M2* nmos_5p0*
           nmos_1p2* pmos_5p0* pmos_1p2* via1_* ypass_gate* G_ring_* dcap_103* din_* mux821_* rdummy_* pmoscap_*
           xdec_* ypredec* xpredec* prexdec_* xdec8_* xdec16_* xdec32_* sa_*}

crashbackups disable
gds noduplicates true
gds readonly true
gds maskhints true
foreach g $flat { gds flatglob $g }
gds read $out/chip_top.gds
load chip_top
select top cell

drc euclidean on
drc style drc(full)
drc check
drc catchup
set f [open $rep/drc_magic.rpt w]
set n 0
set um [cif scale out]
foreach {why boxes} [drc listall why] {
  # one line per error: rule, then the box in microns
  foreach box $boxes {
    puts $f "$why\t[join [lmap v $box {format %.2f [expr {$v * $um}]}] { }]"
  }
  incr n [llength $boxes]
}
puts $f "total $n"
close $f
quit -noprompt
