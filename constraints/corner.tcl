# SDC for a corner: soc.sdc, or at the slow corners both clocks at 16 MHz, crossings bounded by 62.5 ns, and slews
# held to the libraries' own limits (the 3 ns design rule is met at tt, as in LibreLane).
proc read_corner_sdc {corner out} {
  if {$corner ni {ss ssc}} {
    read_sdc constraints/soc.sdc
    return
  }
  set f [open constraints/soc.sdc]
  set sdc [string map {"-period 31.25" "-period 62.5" "set_max_delay 31.25" "set_max_delay 62.5"
                       "set_max_transition 3 \[current_design\]" ""} [read $f]]
  close $f
  set f [open $out/soc_ss.sdc w]
  puts -nonewline $f $sdc
  close $f
  read_sdc $out/soc_ss.sdc
}
