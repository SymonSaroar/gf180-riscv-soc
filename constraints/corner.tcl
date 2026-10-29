# SDC for a corner: soc.sdc, or at the slow corners both clocks at 20 MHz and crossings bounded by 50 ns.
proc read_corner_sdc {corner out} {
  if {$corner ni {ss ssc}} {
    read_sdc constraints/soc.sdc
    return
  }
  set f [open constraints/soc.sdc]
  set sdc [string map {"-period 25" "-period 50" "set_max_delay 25" "set_max_delay 50"} [read $f]]
  close $f
  set f [open $out/soc_ss.sdc w]
  puts -nonewline $f $sdc
  close $f
  read_sdc $out/soc_ss.sdc
}
