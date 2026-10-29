# SoC specification v3

## Target

| Item | Value |
|---|---|
| Process | GF180MCU, `gf180mcuD` (5 metal layers) |
| Standard cells | `gf180mcu_fd_sc_mcu7t5v0` |
| I/O cells | `gf180mcu_fd_io` |
| SRAM | `gf180mcu_fd_ip_sram__sram512x8m8wm1` |
| Supply | 3.3 V for core and I/O (the fd_io cells join VDD to DVDD and VSS to DVSS) |
| Clocks | `clk` for the system and `mclk` for the SDRAM controller: 32 MHz at the typical corner, 16 MHz at the slow corner |
| Form | wafer.space 1x1 slot: 3932 x 5122 µm die, 26 µm seal ring, 74 pads at the wafer.space chip-on-board positions (56 signal, 8 DVDD, 10 DVSS) |

## Blocks

| Block | RTL | Notes |
|---|---|---|
| CPU | `rv32i.v` | RV32IM + Zicsr, 5 stages (IF, ID, RR, EX, WB), machine mode only |
| Instruction cache | `icache.v` | SDRAM code. Direct-mapped, 64 lines of 32 bytes, data in a 2 KB single-port SRAM |
| Boot loader | `boot.v` | Copies 2 KB from SPI flash to SRAM, then releases the CPU |
| Interconnect | `axil_ic.v` | AXI4-Lite, 2 masters, 4 slaves, one transaction at a time. Master 1 is the boot loader (writes) and the instruction cache (reads) |
| SRAM | `sram_axil.v`, `sram_2k.v` | 2 KB from four 512 x 8 macros, one per byte lane, one port shared by the bus and instruction fetch |
| APB bridge | `axil2apb.v` | AXI4-Lite to APB, five zero-wait slaves |
| UART | `uart.v` | 8N1, programmable divider |
| GPIO | `gpio.v` | 8 bidirectional pins with output enables and alternate functions |
| SPI | `spi.v` | Master, mode 0, SCLK = clk/2, MISO sampled on the falling SCLK edge |
| Timer | `timer.v` | 32-bit mtime/mtimecmp |
| Interrupt controller | `intc.v` | Three level sources, enable mask, drives machine external interrupt |
| SDRAM port | `sdram.v`, `sdram_ctrl.v`, `async_fifo.v` | AXI4-Lite slave on `clk`, SDR SDRAM controller on `mclk`, async FIFOs between |
| Accelerator | `mhs_accel.v` | Machine-health accelerator slot, AXI4-Lite slave 3. On this die it answers the ID register only (see Accelerator interface) |
| Pads | `chip_top.v` | 51 `bi_24t` bidirectional pads, `in_s` for `clk` and `mclk`, `in_c` for the other inputs. No pull resistors, fast slew, CMOS input levels |

## Memory map

| Base | Size | Target |
|---|---|---|
| `0x0000_0000` | 2 KB | SRAM |
| `0x1000_0000` | 4 KB | UART |
| `0x1000_1000` | 4 KB | GPIO |
| `0x1000_2000` | 4 KB | SPI |
| `0x1000_3000` | 4 KB | Timer |
| `0x1000_4000` | 4 KB | Interrupt controller |
| `0x2000_0000` | 64 KB | Accelerator |
| `0x8000_0000` | 32 MB | SDRAM |

## Registers

| Block | Offset | Register |
|---|---|---|
| UART | 0x0 | DATA: write sends, read returns the last byte and clears `rx_valid` |
| | 0x4 | STATUS: bit 0 `tx_busy`, bit 1 `rx_valid` |
| | 0x8 | DIV: clocks per bit, reset 434. Firmware writes `CLK_HZ / 115200` |
| GPIO | 0x0 / 0x4 / 0x8 | OUT / IN / OE |
| | 0xC | ALT: bit n gives pin n's output and enable to the accelerator |
| SPI | 0x0 | CS: bit 0 drives `spi_cs_n` |
| | 0x4 | DATA: write starts a byte, read returns the received byte |
| | 0x8 | STATUS: bit 0 busy |
| Timer | 0x0 / 0x4 | MTIME / MTIMECMP |
| INTC | 0x0 / 0x4 | PENDING (bit 0 UART rx, bit 1 SPI idle, bit 2 accelerator) / ENABLE |
| Accelerator | 0x0 | ID, `0x4d48_5331` |

## CPU

- Reset vector `0x0`.
- Fetch reads the SRAM for addresses below `0x8000_0000` and the instruction cache above it, into an instruction register. Fetch does not wait for a cache hit: after a miss, the next fetch goes back to the address that missed. A bus access to the SRAM takes the port; the fetch in that cycle misses and goes back the same way.
- RR reads the register file, with forwarding from EX. Branches and jumps resolve in EX. A taken branch or jump costs two cycles.
- MUL, MULH, MULHSU and MULHU take 2 extra cycles. DIV, DIVU, REM and REMU take 32 extra cycles.
- One load or store in flight, driven on the bus from WB registers. An instruction that reads a register still being loaded waits in RR until the cycle after the response.
- CSRs: `mstatus`, `mie`, `mip`, `mtvec`, `mepc`, `mcause`. `mret` supported.
- Interrupts: machine timer and machine external. No synchronous exceptions.
- `fence`, `ecall`, `ebreak` and `wfi` execute as no-ops.

## SDRAM

| Item | Value |
|---|---|
| Device | 16-bit SDR SDRAM, 4 banks x 8192 rows x 512 columns (MT48LC16M16A2 class), 3.3 V |
| Clock | `mclk`, forwarded to the device as `sdram_clk` |
| Access | One 32-bit word: ACTIVE, then READ or WRITE with auto-precharge, burst of 2 |
| Address | Row = addr[24:12], bank = addr[11:10], column = {addr[9:2], beat} |
| Mode | CAS latency 3, burst length 2, sequential |
| Timing (cycles) | tRCD 2, tRP 2, tRFC 7, tMRD 2, tWR 2 |
| Refresh | Every 120 cycles: 7.5 µs at 16 MHz, 3.75 µs at 32 MHz |
| Power-up | 3200 cycles (100 µs at 32 MHz), precharge all, 2 auto refresh, mode register set |
| Pins | Driven from falling-edge registers of `mclk`; read data captured on the rising edge a cycle after the SDRAM clock edge |
| Clock crossing | Command and response async FIFOs, 4 entries, Gray-coded pointers |

## Instruction cache

| Item | Value |
|---|---|
| Cached range | `0x8000_0000` and up |
| Organization | Direct-mapped, 64 lines x 32 bytes = 2 KB |
| Tags | 14 bits (addr[24:11]) plus valid, in flops |
| Lookup | Same timing as the SRAM: address in one cycle, data and hit the next |
| Miss | 8 AXI4-Lite reads; the line becomes valid one cycle after the last word is written. A refill write takes the SRAM port, and the lookup in that cycle misses |

## Boot

- Reset holds the CPU while the boot loader sends `0x03 00 00 00` and streams 2048 bytes into SRAM.
- The flash pins switch to the SPI peripheral when boot finishes.
- The first-stage program in SRAM reads a length word at flash `0x800`, copies the program that follows into SDRAM at `0x8000_0000`, and jumps to it. That program keeps its zeroed data and stack in SRAM.

## Accelerator interface

`mhs_accel.v` holds the machine-health accelerator, which is made on Run 4. On this die the module answers ID, reads 0 elsewhere, ignores writes and leaves its pins idle. Its ports, clock, bus behaviour, pins and budget are fixed here; everything inside the module belongs to the accelerator.

### Ports

| Port | Dir | Width | Description |
|---|---|---|---|
| `clk` | in | 1 | System clock, the same `clk` as the CPU |
| `rst` | in | 1 | Synchronous reset, active high |
| `awaddr` | in | 16 | Write byte address in the 64 KB window |
| `awvalid`, `awready` | in, out | 1 | Write address handshake |
| `wdata` | in | 32 | Write data |
| `wstrb` | in | 4 | Byte strobes |
| `wvalid`, `wready` | in, out | 1 | Write data handshake |
| `bvalid`, `bready` | out, in | 1 | Write response handshake |
| `araddr` | in | 16 | Read byte address in the 64 KB window |
| `arvalid`, `arready` | in, out | 1 | Read address handshake |
| `rdata` | out | 32 | Read data |
| `rvalid`, `rready` | out, in | 1 | Read data handshake |
| `irq` | out | 1 | Level interrupt, INTC source 2 |
| `spi_sclk`, `spi_mosi`, `spi_cs_n` | out | 1 each | Sensor SPI master, GPIO 0, 1 and 3 |
| `spi_miso` | in | 1 | Sensor SPI, GPIO 2 |
| `pdm_clk` | out | 1 | PDM microphone clock, GPIO 4 |
| `pdm_dat` | in | 1 | PDM microphone data, GPIO 5 |
| `sensor_int` | in | 1 | Sensor interrupt, GPIO 6 |

### Bus

- AXI4-Lite subset, 32-bit data. There are no BRESP, RRESP or PROT signals: every transfer completes as OKAY.
- The interconnect presents a write's address and data in the same cycle and holds them until `awready` and `wready`, which must rise together. It presents one transaction at a time.
- `bvalid` and `rvalid` with `rdata` hold until `bready` and `rready`.
- Any number of wait cycles is allowed. The CPU stalls on the access while it waits.

### Pins

- Firmware hands GPIO 0, 1, 3 and 4 to the accelerator by setting those bits in the GPIO ALT register. While a bit is set, the pin's output enable follows the accelerator: on for GPIO 0, 1, 3 and 4, off for 2, 5 and 6.
- `spi_miso`, `pdm_dat` and `sensor_int` come straight from the pads, unsynchronized. GPIO 7 stays a plain GPIO.
- The pads are 3.3 V CMOS. The sensor SPI runs in mode 0 or 3 with SCLK at most 10 MHz, the IIS3DWB's limits.

### Timing and size

- Everything runs on `clk` and closes timing with the rest of the chip at both clock targets: 32 MHz at the typical corner and 16 MHz at the slow corner (125 °C, 3.0 V). On `gf180mcu_fd_sc_mcu7t5v0` at 3.3 V, the CPU's multiplier and execute stage are the reference for logic depth: about 27 ns at the typical corner after clock tree and global routing.
- Clock dividers for SCLK and the PDM clock are registers, so firmware sets them for the board's oscillator.
- At most 1.2 mm² of standard cells and 16 `gf180mcu_fd_ip_sram` macros of 512 x 8 or smaller (8 KB).
- SRAM macros take CEN from a flop. CEN is high during reset and goes low afterwards; the foundry model ignores the macro until it sees that edge.

### RTL rules

- Verilog 2005 that Yosys `read_verilog` and Icarus Verilog read, Verilator `-Wall` lint clean.
- One clock, rising edge only, no latches, no `initial` blocks. Every control register resets.
- The only cells instantiated by name are the SRAM macros above.

## Pins

| Pin | Dir | Notes |
|---|---|---|
| `clk` | in | Schmitt-trigger input |
| `rst_n` | in | Synchronized internally |
| `uart_tx`, `uart_rx` | out, in | `uart_rx` synchronized |
| `gpio[7:0]` | inout | Input synchronized; alternate functions for the accelerator |
| `spi_cs_n`, `spi_sclk`, `spi_mosi`, `spi_miso` | out, out, out, in | Boot flash and general SPI |
| `mclk` | in | Schmitt-trigger input |
| `sdram_clk` | out | Forwarded `mclk` |
| `sdram_cke`, `sdram_cs_n`, `sdram_ras_n`, `sdram_cas_n`, `sdram_we_n` | out | Command |
| `sdram_ba[1:0]`, `sdram_a[12:0]`, `sdram_dqm[1:0]` | out | Bank, address, byte mask |
| `sdram_dq[15:0]` | inout | Data |

## Pad ring

Pads sit at the wafer.space 1x1 chip-on-board positions: 17 pads at a 180 µm pitch on the north and south sides and 20 at 211 µm on the east and west sides, with `gf180mcu_fd_io__cor` corners and fd_io fillers between. The supply pads are where the wafer.space template puts them. The SDRAM pins run around the east, north and west sides in the order of the device's package pins.

| Side | Pads, in coordinate order |
|---|---|
| South | `clk`, `rst_n`, `spi_cs_n`, `spi_sclk`, `spi_mosi`, `spi_miso`, `uart_tx`, `uart_rx`, DVSS, `gpio[0:7]` |
| East | DVDD, DVSS, `sdram_dq[0:5]`, DVDD, DVSS, `sdram_dq[6:7]`, `sdram_dqm[0]`, `sdram_we_n`, `sdram_cas_n`, `sdram_ras_n`, DVSS, DVDD, DVSS, DVDD |
| North | `sdram_a[12]`, `sdram_a[11]`, `sdram_a[9:4]`, DVSS, `sdram_a[3:0]`, `sdram_a[10]`, `sdram_ba[1:0]`, `sdram_cs_n` |
| West | DVDD, DVSS, DVDD, DVSS, `sdram_dq[15:10]`, DVDD, DVSS, `sdram_dq[9:8]`, `sdram_dqm[1]`, `mclk`, DVDD, DVSS, `sdram_clk`, `sdram_cke` |

The wafer.space QR code, shuttle ID, project ID and marker cells sit at the template's locations.

## I/O timing

| Interface | Budget |
|---|---|
| Board | 1 ns input edges, 5 pF on every output |
| SDRAM | MT48LC16M16A2-75: tIS 1.5 ns, tIH 0.8 ns, tAC 5.4 ns, tOH 2.7 ns, 1 ns board round trip |
| SPI flash | 2 ns setup, 3 ns hold, 7 ns clock to output, 0.5 ns of board each way |
| UART, GPIO, reset | Asynchronous |

## Signoff

| Corner | Cells and SRAM | Pads | Interconnect | Checks | Clocks |
|---|---|---|---|---|---|
| tt | tt_025C_3v30 | tt_025C_3v30 | nominal | setup, hold, slew, load | 32 MHz |
| ss | ss_125C_3v00 | ss_125C_2v97 | max | setup, hold, slew and load to library limits | 16 MHz |
| ssc | ss_n40C_3v00 | ss_125C_2v97 | max | setup, hold, slew and load to library limits | 16 MHz |
| ff | ff_n40C_3v60 | ff_n40C_3v63 | min | setup, hold | 32 MHz |
| ffh | ff_125C_3v60 | ff_125C_3v63 | min | setup, hold | 32 MHz |

Every corner has 5% on-chip variation on cell and wire delays and 0.25 ns of clock uncertainty. The pad library has no cold slow corner; the cold slow corner takes the hot one. At the slow corners the clock-domain crossings are bounded by 62.5 ns. The typical corner limits transitions to 3 ns and fanout to 10; the slow corners use the libraries' transition limits (15.6 ns for cells, 7.09 ns for the SRAM). Pad pins are waived for slew and fanout, with the evidence in `signoff/waivers.txt`.

| Check | Requirement |
|---|---|
| Precheck | `precheck.py --cob` from wafer-space/gf180mcu-precheck passes |
| DRC | The PDK's KLayout deck (`all,-antenna,-density,-cup`, as the precheck runs it) on the whole GDS gates tape-out; Magic DRC on the whole GDS is reported |
| Antenna, density | The PDK's KLayout antenna and density decks |
| Fill | COMP, Poly2 and metal fill from the PDK's `fill_all.rb` |
| Electromigration | Every power-grid segment and via within the tech LEF's average-current limits |
| Equivalence | The routed netlist proven equivalent to the synthesized one, with flops, SRAMs and pads as matched cut points |
| LVS | Netgen on the Magic extraction |

## Verification

- `make sim` simulates the chip with the PDK pad and SRAM models at 32 MHz: it boots from a flash model, runs the program from SDRAM through the instruction cache, and checks 52 RV32IM cases, the timer and UART interrupts, a SPI flash read, SDRAM word, halfword and byte accesses in four rows across three banks, the accelerator ID and its pins through the GPIO alternate functions, and an 8x8 matrix multiply against shift-and-add products.
- The SDRAM model flags protocol errors: access to a closed bank, tRCD, refresh with an open bank, refresh interval, commands before the mode register is set.
- `make gls_sdf` runs the same test on the routed netlist with the typical-corner SDF. Every SDF delay annotates; iverilog does not run timing checks, which STA covers.
- `make lint` runs Verilator lint.
