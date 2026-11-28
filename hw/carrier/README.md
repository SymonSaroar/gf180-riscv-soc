# GF180 RISC-V SoC carrier board

This board runs the RV32IM SoC from this repository after fabrication. The die comes mounted on a wafer.space chip-on-board (COB) module, and the module plugs into a 70-pin socket on this board. An RP2040 connects the chip to a PC over one USB-C cable. It bridges the chip's UART, programs the boot flash, drives reset and both clocks, switches and measures the module supply, and reads the GPIO pins. The board also carries the chip's 32 MB SDRAM and its boot flash.

## Status

| Item | State |
|---|---|
| Schematic, rev A | 3 sheets, 77 parts. ERC: 0 errors, 0 warnings. |
| Layout | Not started |
| Hardware | Not built |

## Sheets

| Sheet | References | Contents |
|---|---|---|
| Host | 1 to 49 | USB-C, ESD array, RP2040 with its flash, crystal, buttons, series resistors and status LED |
| Power | 50 to 99 | 3.3 V regulator, module power switch, module current monitor, mounting holes |
| Module | 100 to 199 | Module socket, SDRAM, boot flash and its bus switch, GPIO header |

Each sheet draws one chip per dashed box, wired to its own resistors and capacitors. Boxes and sheets connect through labels. A note under each box gives the source of its values.

## Connectors

| Ref | Part | Signals |
|---|---|---|
| J1 | USB-C receptacle, HRO TYPE-C-31-M-12 | VBUS, D+, D-, CC1, CC2 |
| J100 | 70-pin 0.4 mm socket, HCTL HC-PBB40C-70DS-0.4V-2.0-02 | 56 chip signals, 8 supply pins, 6 ground pins |
| J101 | 2 x 6 pin header, 2.54 mm | 3V3, GND, `gpio0` to `gpio7`, `uart_tx`, `uart_rx` |
| SW1 | Push button | RP2040 BOOTSEL |
| SW2 | Push button | RP2040 reset |

## Module socket

The module carries the plug HC-PBB40C-70DP-0.4V-02 on its bottom side. Socket pin n mates module pin `71 - n`. The socket symbol names each pin after the die pad it reaches. Pad number N in `reports/01-signoff/pads.csv` is module pin name `pad_(N-1)`.

All 8 supply pins of the module (VDD_IO, VDD_CORE and PWR_AUX) connect to `VDD_DUT`, because the chip's GF180 I/O cells join the core supply to the I/O supply. The module carries a 1 uF capacitor at each supply pad. C100 to C102 add 10 uF and 2 x 100 nF at the socket.

## Power

1. J1 takes 5 V from the USB host. 5.1 k on CC1 and CC2 make the board a USB-C sink at default current.
2. U50 (AMS1117-3.3) makes `3V3` for the RP2040, the SDRAM, both flash chips and the module switch.
3. U51 (AP2171WG-7) switches `3V3` to the module. R51 keeps it off until the RP2040 turns it on. Its flag output goes to the RP2040.
4. R53 (0.1 ohm) sits between the switch and `VDD_DUT`. U52 (INA219, I2C address 0x40) measures the current through it. Full scale is 400 mA at gain 1, in 0.1 mA steps.

The chip draws 157 mW at the typical corner at 32 MHz, pads included, from the power analysis of the final layout.

## RP2040 pins

| GPIO | Function | Net | Path |
|---|---|---|---|
| 0 | SPI0 RX | `RP_FL_MISO` | Bus switch B2 |
| 1 | SPI0 CSn | `RP_FL_CS` | Bus switch B2 |
| 2 | SPI0 SCK | `RP_FL_SCK` | Bus switch B2 |
| 3 | SPI0 TX | `RP_FL_MOSI` | Bus switch B2 |
| 4 | I2C0 SDA | `I2C_SDA` | INA219, 4.7 k pull-up |
| 5 | I2C0 SCL | `I2C_SCL` | INA219, 4.7 k pull-up |
| 6 | Output | `DUT_EN` | Module power switch enable |
| 7 | Input | `DUT_FLG_N` | Module power switch fault flag |
| 8 | Output | `FLASH_SEL` | Bus switch select |
| 10 to 17 | PIO or GPIO | `gpio0` to `gpio7` | 330 ohm arrays RN1, RN2 |
| 19 | Output | status LED | 1 k and D1 |
| 21 | GPOUT0 | `clk` | 33 ohm R1 |
| 24 | GPOUT2 | `mclk` | 33 ohm R2 |
| 26 | Output | `rst_n` | 330 ohm array RN3 |
| 28 | UART0 TX | `uart_rx` | 330 ohm array RN3 |
| 29 | UART0 RX | `uart_tx` | 330 ohm array RN3 |

GPIO 9, 18, 20, 22, 23, 25 and 27 are not connected. The 330 ohm resistors limit the current into an unpowered module through its pad ESD diodes. The 33 ohm resistors terminate the clock lines at the source.

The chip runs both clocks at 32 MHz at the typical corner and at 16 MHz at the slow corner (`docs/spec_v3.md`).

## Boot flash

The chip boots from U102 (W25Q32JVSSIQ). It drives `spi_cs_n`, `spi_sclk` and `spi_mosi` at all times, also during reset. So U101 (SN74CBTLV3257) connects the flash to one side at a time:

| `FLASH_SEL` | Flash connects to |
|---|---|
| Low | The module (B1 ports) |
| High | The RP2040 (B2 ports) |

R102 pulls `FLASH_SEL` high, so the RP2040 side is selected at power-up. The output enable of U101 is tied low. The pin map and function table come from TI data sheet SCDS040N.

To program the boot flash:

1. Drive `rst_n` low, or switch the module off with `DUT_EN`.
2. Drive `FLASH_SEL` high.
3. Write the image over SPI0.
4. Drive `FLASH_SEL` low.
5. Switch the module on and release `rst_n`.

At reset the chip's boot loader reads 2 KB from address 0 into SRAM with command 0x03. That first-stage program then copies the main program from address 0x800 into SDRAM.

## SDRAM

U100 (W9825G6KH-6) has 4 banks of 8192 rows by 512 columns, 16 bits wide, at 3.3 V. This is the organization that the chip's SDRAM controller drives. R100 (22 ohm) terminates `SDRAM_CLK` at the socket. Each VDD and VDDQ pin has 100 nF, and C103 adds 10 uF.

## Main parts

| Ref | Part | LCSC |
|---|---|---|
| U2 | Raspberry Pi RP2040 | C2040 |
| U3 | Winbond W25Q128JVSIQ, RP2040 program flash | C97521 |
| Y1 | YXC X322512MSB4SI, 12 MHz | C9002 |
| U1 | ST USBLC6-2SC6 | C7519 |
| U50 | AMS1117-3.3 | C6186 |
| U51 | Diodes AP2171WG-7 | C110466 |
| U52 | TI INA219AIDCNR | C87469 |
| U100 | Winbond W9825G6KH-6 | C62246 |
| U101 | TI SN74CBTLV3257PWR | C7637 |
| U102 | Winbond W25Q32JVSSIQ, chip boot flash | C179173 |
| J100 | HCTL HC-PBB40C-70DS-0.4V-2.0-02 | C19089262 |
| RN1 to RN3 | UNI-ROYAL 4D02WGJ0331TCE, 4 x 330 ohm | C43557 |

Every part except the mounting holes has MPN and LCSC fields for JLCPCB assembly.

## Files

| File | Contents |
|---|---|
| `carrier.kicad_pro` | KiCad 10 project |
| `carrier.kicad_sch` | Root sheet |
| `host.kicad_sch`, `power.kicad_sch`, `module.kicad_sch` | The three sheets |
| `carrier.kicad_sym`, `sym-lib-table` | Module socket symbol |
| `carrier.pretty`, `fp-lib-table` | Module socket footprint |
