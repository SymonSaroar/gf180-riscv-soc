# Complete RTL-to-GDSII implementation of a RISC-V SoC on GF180MCU

Migrated from [sky130-riscv-soc](https://github.com/SymonSaroar/sky130-riscv-soc) (branch `main` at [`68b2813`](https://github.com/SymonSaroar/sky130-riscv-soc/tree/68b2813)).

A system-on-chip (SoC) puts a processor, memory and peripherals on one die. This repository takes a small RISC-V SoC from RTL to GDSII, the layout file a foundry builds the chip from, on the GlobalFoundries GF180MCU process with open-source tools. The layout targets a wafer.space 1x1 slot with chip-on-board pads. Each result of the flow is committed with its reports, and the journal records what it showed and what changed next.

## The SoC

```
                fetch below 0x8000_0000     +----------------+
   +----------+---------------------------->| 2 KB SRAM      |---+ bus port,
   | RV32IM   |                             +----------------+   | shared with fetch
   | core     |---------------------------->| 2 KB I-cache   |---+ refill
   +----------+ fetch from 0x8000_0000      +----------------+   |
        | AXI4-Lite                                              |
        v                                                        v
  +-----------------------------------------------------------------+
  |                    AXI4-Lite interconnect                       |
  +-----------------------------------------------------------------+
     ^ boot loader         |                  |                  |
     |                     v                  v                  v
  SPI flash        AXI4-Lite to APB    expansion slot    async FIFOs (clk/mclk)
                           |           0x2000_0000              |
     +------+------+-----+-------+------+                SDRAM controller
     | UART | GPIO | SPI | timer | INTC |                    (32 MHz)
     +------+------+-----+-------+------+                       |
                                                         32 MB SDR SDRAM
```

The core implements RV32IM with the Zicsr extension in five stages: fetch, decode, register read, execute and write-back. It runs in machine mode, forwards results from the execute stage, and resolves branches there, so a taken branch costs two cycles. A multiply takes 2 extra cycles and a divide 32. The core handles the machine timer and machine external interrupts.

At reset the boot loader copies 2 KB from the SPI flash into the SRAM and releases the core. That first program copies the main program from flash address `0x800` into SDRAM at `0x8000_0000` and jumps to it. Code then runs from SDRAM through a direct-mapped instruction cache of 64 lines of 32 bytes, and data and stack stay in the SRAM.

GF180 has no dual-port SRAM macro. Each 2 KB memory is four 512 x 8 single-port macros, one per byte lane. In the SRAM a bus access takes the port, and the core replays a fetch that loses it. In the instruction cache a refill write takes the port, and the lookup in that cycle reports a miss.

The SDRAM controller drives a 16-bit SDR SDRAM of 4 banks of 8192 rows by 512 columns. It runs on its own clock, `mclk`, behind asynchronous FIFOs. An AXI4-Lite to APB bridge serves five peripherals:
- UART, 8N1 with a programmable divider
- GPIO, 8 pins with output enables and alternate functions
- SPI master, mode 0, which also reads the boot flash
- timer, 32-bit `mtime` and `mtimecmp`
- interrupt controller with three level sources

The interconnect's fourth slave is an expansion slot: a 64 KB window at `0x2000_0000` with interrupt source 2 and seven GPIO alternate functions. In this design it answers an ID register.

Details are in [docs/spec_v3.md](docs/spec_v3.md). The SoC sits in a ring of GF180 I/O cells (`gf180mcu_fd_io`): 51 bidirectional pads, Schmitt-trigger inputs for the two clocks and CMOS inputs for the rest. The I/O cells join the core supply to the I/O supply, so the chip runs from one 3.3 V supply.

## The chip

![chip layout](reports/01-signoff/layout.png)

| | |
|---|---|
| Die | 3.93 x 5.12 mm (wafer.space 1x1 slot), 26 µm seal ring, 74 pads at the wafer.space chip-on-board positions: 56 signal, 8 DVDD and 10 DVSS |
| Process | GF180MCU `gf180mcuD`, 5 metal layers, `gf180mcu_fd_sc_mcu7t5v0` cells at 3.3 V |
| Clocks | `clk` and `mclk` at 32 MHz at the typical corner, 16 MHz at the slow corner |
| Timing | Setup and hold met at 5 corners with a 5% on-chip-variation derate and 0.25 ns of clock uncertainty (table below) |
| Power | 110.85 mW without the pad cells and 157 mW with them, at the typical corner. 0.19 mV IR drop from the supply pads. Every power-grid segment within its electromigration limit, the worst at 40% on Metal5 |
| Physical checks | 0 KLayout DRC errors on the whole GDS with the PDK deck as the wafer.space precheck runs it, 0 Magic DRC errors, LVS match, 0 antenna violations, 0 density errors. COMP, Poly2 and metal fill from the PDK fill script |
| Precheck | wafer.space `precheck.py --cob` passed: pad mask match, and 0 density, zero-area polygon, antenna, Magic DRC and KLayout DRC errors |
| Equivalence | The routed netlist is proven equivalent to the synthesized one |
| Simulation | The test passes on the RTL and on the routed netlist with the typical-corner delays, every SDF delay annotated |

| Corner | Cells and SRAM | Interconnect | Clock | Setup WNS | Hold WNS |
|---|---|---|---|---|---|
| tt | 25 °C, 3.3 V | nominal | 32 MHz | +1.313 ns | +0.527 ns |
| ss | 125 °C, 3.0 V | maximum | 16 MHz | +0.327 ns | +1.364 ns |
| ssc | -40 °C, 3.0 V | maximum | 16 MHz | +18.879 ns | +0.880 ns |
| ff | -40 °C, 3.6 V | minimum | 32 MHz | +9.657 ns | +0.175 ns |
| ffh | 125 °C, 3.6 V | minimum | 32 MHz | +6.752 ns | +0.351 ns |

## Results

All numbers come from `reports/metrics.csv`, which `make metrics` updates. Timing is at the typical corner with OpenRCX parasitics unless a column says otherwise. `wns_ss_ns` and `fmax_ss_mhz` come from the hot slow corner, `wns_ssc_ns` from the cold slow corner, and `whs_ff_ns` and `whs_ffh_ns` from the cold and hot fast corners. `slew_viol` leaves out the pad pins waived in `signoff/waivers.txt`, and `power_mw` leaves out the pad cells. The DRC, antenna and density columns count errors on the whole filled GDS.

<!-- metrics -->
| run | wns_ns | whs_ns | viol_endpoints | fmax_mhz | wns_mclk_ns | wns_ss_ns | fmax_ss_mhz | wns_ssc_ns | whs_ff_ns | whs_ffh_ns | slew_viol | cap_viol | antenna_nets | power_mw | ir_drop_mv | route_drc | magic_drc | klayout_drc | klayout_antenna | density | lvs | em_viol | lec |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 01-signoff | 1.313 | 0.527 | 0 | 33.4 | 6.877 | 0.327 | 16.1 | 18.879 | 0.175 | 0.351 | 0 | 0 | 0 | 110.85 | 0.19 | 0 | 0 | 0 | 0 | 0 | match | 0 | equivalent |
<!-- /metrics -->

## Journal

- [Memories, pads, cell library and clocks](docs/journal/port-to-gf180.md)
- [Place and route](docs/journal/place-and-route.md)

## Layout of the repo

| Path | Contents |
|---|---|
| `rtl/` | SoC RTL. `chip_top.v` adds the GF180 pad cells |
| `tb/` | Testbench, SPI flash and SDRAM models, firmware |
| `constraints/` | SDC, and the script that writes the slow-corner copy |
| `synthesis/` | Yosys script |
| `floorplan/`, `placement/`, `cts/`, `routing/` | OpenROAD stage scripts. `floorplan/padring.tcl` places the pads at the wafer.space chip-on-board positions |
| `power/` | Static IR drop and electromigration |
| `extraction/` | OpenRCX |
| `sta/` | OpenSTA signoff timing and power at five corners, and the SDF for Icarus Verilog |
| `signoff/` | KLayout stream-out with seal ring and PDK fill, Magic DRC and extraction, Netgen LVS, equivalence check, bond pad list, waivers |
| `ip/` | wafer.space ID and marker cells |
| `reports/<name>/` | Reports kept for each committed result |
| `docs/` | Spec and journal |
| `hw/carrier/` | KiCad project of a carrier board for the chip-on-board module |

## Running it

```
make sim                # RTL simulation with firmware
make lint               # Verilator lint
make gls RUN=dev        # synthesized netlist, flops starting at 0 and at 1
make gls_sdf RUN=dev    # routed netlist with the signoff delays
make all RUN=dev        # synthesis through signoff, then metrics
make <stage> RUN=dev    # synth floorplan place cts route rcx sta ir em gds pads render magic klayout_drc density antenna lvs lec metrics
```

`PDK_ROOT` is `~/.ciel`, with `gf180mcuD` installed through Ciel. Build outputs go to `build/<RUN>/`. The wafer.space precheck runs from [gf180mcu-precheck](https://github.com/wafer-space/gf180mcu-precheck): `python3 precheck.py --input build/<RUN>/chip_top.gds --slot 1x1 --cob`.

## Tools

| Tool | Version |
|---|---|
| Yosys | 0.69+185 |
| OpenROAD | 26Q2-1164-g08f67ee5ec |
| OpenSTA | 3.1.0 |
| KLayout | 0.30.12 |
| Magic | 8.3.684 |
| Netgen | 1.5.324 |
| Icarus Verilog | 14.0 (devel) |
| Verilator | 5.053 |
| PDK | `gf180mcuD`: layout with open_pdks 792ef67, precheck also passed with 2fdf40d |
