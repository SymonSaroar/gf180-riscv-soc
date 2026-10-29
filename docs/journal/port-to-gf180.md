# Port to GF180MCU

The SoC from sky130-riscv-soc `main` moves to GlobalFoundries GF180MCU (`gf180mcuD`, five metal layers) for a wafer.space shuttle slot: a 3.93 x 5.12 mm die with a 3.05 x 4.24 mm core inside the wafer.space pad frame. The imported RTL, firmware and testbench pass the same test as on SKY130: 11.928 ms, 13,233 cold and 12,484 warm benchmark cycles.

| Change | Test ends (ms) | Benchmark cold / warm (cycles) |
|---|---|---|
| SKY130 import | 11.928 | 13,233 / 12,484 |
| Single-port GF180 SRAMs | 12.001 | 13,233 / 12,484 |
| GF180 pads, eight GPIOs | 11.980 | 13,233 / 12,548 |
| 40 MHz clocks, rising-edge SDRAM read capture | 19.965 | 13,198 / 12,541 |
| Accelerator slot | 20.772 | 13,198 / 12,484 |

## SRAM

GF180 has no dual-port SRAM macro. Each 2 KB memory is now four `gf180mcu_fd_ip_sram__sram512x8m8wm1` macros (431.86 x 484.88 µm), one per byte lane, behind one port (`sram_2k.v`).

On SKY130 the second read port served instruction fetch in both memories. In the 2 KB SRAM a bus access now takes the port, and the fetch in that cycle comes back with `i_valid` low. The core already replays a fetch that misses the I-cache, and it replays this one the same way. In the I-cache a refill write takes the port, and the lookup in that cycle reports a miss so stale data never hits.

The SRAM model accepts accesses only after CEN has been high and then low. CEN follows reset, and every macro reports "memory is operational" when reset ends.

Only the boot loader runs from the SRAM, so only the loader loses cycles: the test ends 73 µs later. The benchmark runs from SDRAM through the I-cache and takes the same number of cycles.

Lint is clean. The PDK's SRAM black box leaves `Q` undriven, which `lint.vlt` waives for that file only. Seven width warnings in `rv32i.v` and `intc.v` now have explicit sign and zero extension.

## Pads

wafer.space bonds the dies to its chip-on-board PCBs at fixed positions: 74 pads, 17 on the north and south sides at a 180 µm pitch and 20 on the east and west sides at 211 µm. The 18 supply pads (8 DVDD, 10 DVSS) stay where the wafer.space template puts them, which leaves 56 signal pads. The SKY130 chip had 64, so GPIO goes from 16 pins to 8.

`chip_top.v` instantiates the 56 signal pads from `gf180mcu_fd_io`: 51 `bi_24t` bidirectional pads (27 outputs, 16 SDRAM data, 8 GPIO), `in_s` Schmitt-trigger inputs for `clk` and `mclk`, and `in_c` inputs for `rst_n`, `uart_rx` and `spi_miso`. Every pad cell is 75 µm wide, so a pad's type doesn't move its bond pad. The fd_io cells join the core supply to the I/O supply, and the chip runs from one 3.3 V supply.

The firmware reports the test result on the GPIO pins as `0x50 | pass`. The shorter GPIO constants make the firmware 28 bytes shorter, which moves the benchmark loop against the I-cache's 32-byte lines: the warm benchmark takes 64 more cycles.

Synthesis of `chip_top` gives 23,405 cells and 2.30 mm² without the pads, of which the eight SRAM macros are 1.68 mm².

## Cell library

The PDK has two foundry libraries, `gf180mcu_fd_sc_mcu7t5v0` and `gf180mcu_fd_sc_mcu9t5v0`, both characterized at 3.3 V and 5 V. To compare them, `soc_top` was synthesized with each, placed in a 2.4 mm test core with the SRAMs in a row (global placement at 50% density), and repaired with buffers and sizing against a 20 ns clock. Timing uses wires estimated from placement and ideal clocks.

| | 7-track | 9-track |
|---|---|---|
| Synthesis area, logic / SRAM (mm²) | 0.61 / 1.68 | 0.77 / 1.68 |
| Worst `clk` path at 3.3 V: tt / ss 125 °C / ss -40 °C (ns) | 23.3 / 46.8 / 32.6 | 20.1 / 40.6 / 28.3 |
| Worst `clk` path at 5 V: tt / ss 125 °C / ss -40 °C (ns) | 15.7 / 29.0 / 20.0 | 14.3 / 25.9 / 17.9 |
| Power at tt, 3.3 V, 25 MHz: flops / logic / SRAM / total (mW) | 20.8 / 1.6 / 37.0 / 59.3 | 27.3 / 1.8 / 37.0 / 66.0 |

The hot slow corner is the worst at both voltages. At ss 125 °C nearly every register in the core misses by the same amount: the multiplier, the register file, the operand registers, the fetch PC and the SRAM address. The execute stage and its forwarding set the clock, not a single path.

The SDRAM and the SPI flash are 3.3 V parts, so the chip runs at 3.3 V. The 9-track library is 13 to 15% faster and draws 11% more power, 30% more in the flops. The chip uses `gf180mcu_fd_sc_mcu7t5v0`.

The SRAMs take 62% of the power because all eight macros read every cycle. Enabling each memory only for its accesses (CEN from the fetch address and the bus) made the test time out at the first fetch from SDRAM, with "CEN is not reset, memory is not operational" from the I-cache macros. CEN glitches to X and to 0 for zero time when reset ends, and the model's power-up detector (`cen_dly = #100 CEN`) keeps the glitch value and misses the real falling edge. CEN follows reset again.

## Clocks

The spec sets `clk` and `mclk` to 40 MHz at the typical corner and 20 MHz at the slow corner. The testbench and firmware run at 40 MHz. The SDRAM power-up wait is 4000 cycles (100 µs at 40 MHz) and refresh comes every 150 cycles (7.5 µs at 20 MHz).

At 40 MHz the first run timed out with the CPU's pc at X. Every fetch from SDRAM had its upper halfword X. The SKY130 controller captured read data on the falling edge 1.5 cycles after the SDRAM clock edge, which suited 100 MHz with the SKY130 pad delays. At 25 ns per cycle that edge comes at 37.5 ns: the low half took the second beat and the high half took the released bus.

The read window at the capture flop runs from the clock-out path plus tAC to the next SDRAM edge plus the clock-out path plus tOH. With the fd_io pad delays (2.7 to 4.5 ns per output pad at tt) it spans roughly 10 to 35 ns at the fast corner and 22 to 47 ns at the slow corner. The rising edge one cycle after the SDRAM edge sits inside it at 20 and 40 MHz, so the controller now samples there and the falling-edge input register is gone. Cache refills return one `mclk` cycle sooner, and the cold benchmark drops by 35 cycles.

## Accelerator slot

The interconnect has a fourth slave at `0x2000_0000` (`addr[29]`) for the machine-health accelerator. The interrupt controller takes it as source 2, and a GPIO ALT register gives pins 0, 1, 3 and 4 to its outputs. Pins 2, 5 and 6 feed its inputs straight from the pads. `mhs_accel.v` answers the ID register and keeps the sensor pins idle; spec v1 fixes the ports, bus behaviour, clock, pins and size. The firmware reads the ID and checks that the accelerator's idle chip select reaches GPIO 3 through the alternate function.
