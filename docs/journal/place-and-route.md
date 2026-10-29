# Place and route

The chip now goes from RTL to a GDS that passes the wafer.space precheck for chip-on-board (`precheck.py --cob`). Setup and hold close at all five corners with 5% on-chip variation, the routed netlist is equivalent to the synthesized one, LVS matches, and the timed gate-level simulation passes the full test.

## Clocks at 32 MHz

After clock tree and global routing, the multiplier and execute stage take about 27 ns at the typical corner, more than a 40 MHz cycle (25 ns). The clocks run at 32 MHz at the typical corner (31.25 ns) and 16 MHz at the slow corners. The SDRAM power-up wait is 3200 cycles (100 µs) and refresh comes every 120 cycles (7.5 µs at 16 MHz). The test ends at 24.165 ms with 13,208 cold and 12,484 warm benchmark cycles; the more frequent refresh costs the cold run 10 cycles.

## Floorplan

The die is 3.93 x 5.12 mm with a 3.05 x 4.24 mm core. The 74 pads are spread with LibreLane's pad rule, which reproduces the wafer.space bond-pad mask exactly. The QR code, shuttle, project and marker cells sit at the template's positions, and the seal ring comes from the PDK's PCell.

The eight SRAM macros sit in two rows of four along the south edge, the I-cache mirrored below the data SRAM. Tap cells go every 20 µm, and the power grid follows the template with a macro grid over the SRAMs. Placement targets 50% density, and the core is 23% used.

## Timing closure

Repair works on wires estimated from the global route, and extraction disagreed with the estimate most at the slow corner. OpenRCX's nominal wire capacitance came out at 0.70 times the estimate, while the slow corner's maximum RC made the worst path 2.3 ns slower than estimated. The estimate now scales R and C per corner by the extracted ratios (maximum 1.282 and 1.141, minimum 0.853 and 0.883). After global routing, repair runs once per corner with that corner's libraries: setup at the typical corner with a 0.8 ns margin, setup at the two slow corners with 4 ns, and hold at the two fast corners. The slow-corner gap between estimate and extraction still varied from 1.1 to 3.6 ns between layouts, which sets the 4 ns margin.

The first placement picked `dlyb` delay cells as fanout buffers at 1.8 to 2 ns each, and the worst path missed by 17.8 ns. Delay cells are now off limits except during hold repair.

Clock tree synthesis took the clock pads' core-side nets as roots. Those nets carry no SDC clock, so the latency balancer had nothing to balance: the SRAM tree (two levels) and the register tree (five or six) ended 2.24 ns apart. Letting CTS find the clocks from the SDC traces through the pads to the same nets and balances the two trees. In the final layout the worst setup skew at CTS is 0.95 ns on `clk` and 1.59 ns on `mclk`, both including 0.25 ns of uncertainty.

At the slow corner about 700 core nets exceeded the 3 ns transition limit, most of them SRAM clock pins at 4.37 ns at the end of the macro tree's long wires. Repairing them in the slow-corner session left 228 and pushed setup to -0.76 ns. The 3 ns figure is LibreLane's repair target for the typical corner, and the libraries allow 15.6 ns for cells and 7.09 ns for the SRAM at the slow corner. The slow corners now check transitions against the library limits.

| Corner | Clock | Setup slack (ns) | Hold slack (ns) |
|---|---|---|---|
| tt, 25 °C | 32 MHz | +1.313 | +0.527 |
| ss, 125 °C | 16 MHz | +0.327 | +1.364 |
| ss, -40 °C | 16 MHz | +18.879 | +0.880 |
| ff, -40 °C | 32 MHz | +9.657 | +0.175 |
| ff, 125 °C | 32 MHz | +6.752 | +0.351 |

`mclk` reaches 41.0 MHz at the typical corner and 21.4 MHz at the slow corner. The remaining design-rule items are on pads. The fd_io pad's 1 ns PAD transition limit is the top of its input-slew table, while its output tables run to 50 pF against a 5 pF board load. Its output pins also carry a default fanout limit of 1, which every pad's two loads exceed without reaching the 0.5 pF limit. Both are waived in `signoff/waivers.txt`. One net drives 11 loads against the SDC's soft limit of 10.

## Signoff

| Check | Result |
|---|---|
| KLayout DRC, the PDK deck as the precheck runs it | 0 |
| Magic DRC | 0 |
| Antenna, density | 0, 0 |
| LVS, Netgen on the Magic extraction | Circuits match uniquely |
| Equivalence, routed against synthesized netlist | Equivalent |
| IR drop at the typical corner | 0.19 mV on DVDD, 0.16 mV on DVSS |
| Electromigration | No segment over its limit; worst Metal5 strap at 40% |

The first LVS run disagreed on net count (31,099 against 93,001) because the GF180 cells have well pins VNW and VPW besides VDD and VSS, and nothing connected them. They now join DVDD and DVSS, as in the PDK's LibreLane configuration.

Power at the typical corner is 157 mW: 47 mW in the SRAMs, 46 mW in the pads, 33 mW in the clock tree, 27 mW in the flops and 4.5 mW in the logic.

## Timed simulation

`make gls_sdf` runs the full test on the routed netlist with the typical-corner SDF. Icarus Verilog cannot elaborate the SRAM model's conditional edge paths, so a copy of the model without its specify block returns read data at the SDF's largest clock-to-Q delay, 7.50 ns.

The first run passed with 13,974 unannotated SDF entries on 5,073 cells. The cell library writes `ifnone` on edge-sensitive paths, which IEEE 1364 allows only on simple paths, and Icarus drops those 120 paths. On xor2, xnor2 and the mux2 select pin they are the only paths, so those cells ran without cell delay. The simulation copy of the cell library drops the `ifnone` keyword, and the target fails on any unannotated entry. With every delay annotated, the test passes at 24.165 ms with the same benchmark cycles as RTL.

## Precheck

`precheck.py --cob` on the final GDS passes in 81 minutes: the pad mask matches, and density, zero-area polygons, antenna, Magic DRC and KLayout DRC are all 0.
