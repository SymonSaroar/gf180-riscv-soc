export PDK_ROOT := $(HOME)/.ciel
export PDK     := gf180mcuD
export SCL     ?= gf180mcu_fd_sc_mcu7t5v0
export TOP     ?= chip_top
SRAM   := $(PDK_ROOT)/$(PDK)/libs.ref/gf180mcu_fd_ip_sram/verilog/gf180mcu_fd_ip_sram__sram512x8m8wm1
SRAM_V := $(SRAM).v
IO_V   := $(PDK_ROOT)/$(PDK)/libs.ref/gf180mcu_fd_io/verilog/gf180mcu_fd_io.v
RTL    := $(wildcard rtl/*.v)
CROSS  := riscv64-unknown-elf-
B      := build

.PHONY: fw sim lint clean

# ---------------- firmware and simulation ----------------
fw: $(B)/fw/fw.hex

FW_CC := $(CROSS)gcc -march=rv32im_zicsr -mabi=ilp32 -Os -nostdlib -ffreestanding -Wl,--no-warn-rwx-segments

# flash image: stage 1 loader in the first 2 KB, then the program length and the program
$(B)/fw/fw.hex: $(wildcard tb/fw/*.S tb/fw/*.c tb/fw/*.ld)
	@mkdir -p $(@D)
	$(FW_CC) -T tb/fw/link_sram.ld -o $(B)/fw/loader.elf tb/fw/start.S tb/fw/loader.c
	$(FW_CC) -T tb/fw/link_sdram.ld -o $(B)/fw/fw.elf tb/fw/start.S tb/fw/isa.S tb/fw/main.c
	$(CROSS)objdump -d $(B)/fw/fw.elf > $(B)/fw/fw.lst
	$(CROSS)size $(B)/fw/loader.elf $(B)/fw/fw.elf
	$(CROSS)objcopy -O binary $(B)/fw/loader.elf $(B)/fw/loader.bin
	$(CROSS)objcopy -O binary -j .text -j .data $(B)/fw/fw.elf $(B)/fw/fw.bin
	python3 -c "import struct, sys; a = open(sys.argv[1], 'rb').read().ljust(2048, b'\xff'); \
	  b = open(sys.argv[2], 'rb').read(); b += bytes(-len(b) % 4); \
	  open(sys.argv[3], 'w').write('\n'.join('%02x' % x for x in a + struct.pack('<I', len(b)) + b))" \
	  $(B)/fw/loader.bin $(B)/fw/fw.bin $@

sim: fw
	iverilog -g2012 -s tb_soc -DUSE_POWER_PINS -DFUNCTIONAL -o $(B)/tb_soc \
	  tb/tb_soc.v tb/spi_flash.v $(SRAM_V) tb/sdram_model.v $(RTL) $(IO_V)
	vvp -n $(B)/tb_soc $(SIMARGS)

lint:
	verilator --lint-only -Wall -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-PINCONNECTEMPTY \
	  --top-module soc_top lint.vlt $(filter-out rtl/chip_top.v,$(RTL)) $(SRAM)__blackbox.v

clean:
	rm -rf $(B)

# ---------------- implementation ----------------
RUN ?= dev
OUT := $(B)/$(RUN)
REP := reports/$(RUN)
export OUT REP RUN

.PHONY: synth
synth:
	@mkdir -p $(OUT) $(REP)
	yosys -q -l $(OUT)/synth.log -c synthesis/synth.tcl

.PHONY: floorplan
floorplan:
	openroad -no_init -exit -log $(OUT)/floorplan.log floorplan/floorplan.tcl > /dev/null

.PHONY: place cts
place:
	openroad -no_init -exit -log $(OUT)/place.log placement/place.tcl > /dev/null
cts:
	openroad -no_init -exit -log $(OUT)/cts.log cts/cts.tcl > /dev/null

.PHONY: route
route:
	openroad -no_init -threads max -exit -log $(OUT)/grt.log routing/grt.tcl > /dev/null
	for c in ff ffh ss ssc; do CORNER=$$c openroad -no_init -threads max -exit -log $(OUT)/grt_$$c.log routing/corner.tcl \
	  > /dev/null || exit 1; done
	openroad -no_init -threads max -exit -log $(OUT)/route.log routing/route.tcl > /dev/null
	openroad -no_init -threads max -exit -log $(OUT)/finish.log routing/finish.tcl > /dev/null

MAGIC := magic -dnull -noconsole -rcfile $(PDK_ROOT)/$(PDK)/libs.tech/magic/$(PDK).magicrc
KLT   := $(PDK_ROOT)/$(PDK)/libs.tech/klayout/tech
# the wafer.space precheck's KLayout decks and options
KDRC  := klayout -b -zz -r $(KLT)/drc/gf180mcu.drc -rd input=$(CURDIR)/$(OUT)/chip_top.gds -rd topcell=chip_top \
         -rd variant=$(PDK) -rd workers=8 -rd threads=4

.PHONY: rcx sta ir em gds pads render magic klayout_drc density antenna lvs lec signoff
rcx:
	openroad -no_init -exit -log $(OUT)/rcx.log extraction/rcx.tcl > /dev/null
sta:
	for c in tt ss ssc ff ffh; do CORNER=$$c sta -no_init -exit sta/sta.tcl > $(OUT)/sta_$$c.log || exit 1; done
ir:
	openroad -no_init -threads max -exit -log $(OUT)/ir.log power/ir.tcl > /dev/null
	grep -A6 'Supply voltage' $(OUT)/ir.log > $(REP)/ir.rpt
em:
	klayout -b -r power/em.py > $(OUT)/em.log
gds:
	klayout -b -r signoff/def2gds.py > $(OUT)/gds.log
	klayout -b -zz -r $(KLT)/scripts/fill_all.rb -rd input=$(CURDIR)/$(OUT)/chip_top.nofill.gds \
	  -rd output=$(CURDIR)/$(OUT)/chip_top.gds -rd Metal2_ignore_active=true >> $(OUT)/gds.log
pads:
	klayout -b -r signoff/pads.py > $(OUT)/pads.log
render:
	klayout -b -r signoff/render.py
magic:
	ulimit -n 1024 && $(MAGIC) signoff/magic_drc.tcl > $(OUT)/magic_drc.log
klayout_drc:
	$(KDRC) -rd decks=all,-antenna,-density,-cup -rd report=$(CURDIR)/$(REP)/drc_klayout.lyrdb > $(OUT)/drc_klayout.log
density:
	$(KDRC) -rd decks=density -rd report=$(CURDIR)/$(REP)/density.lyrdb > $(OUT)/density.log
antenna:
	$(KDRC) -rd decks=antenna -rd report=$(CURDIR)/$(REP)/antenna_klayout.lyrdb > $(OUT)/antenna_klayout.log
lvs:
	ulimit -n 1024 && $(MAGIC) signoff/extract.tcl > $(OUT)/extract.log
	netgen -batch source signoff/lvs.tcl > $(OUT)/lvs.log
	{ sed -n "$$(grep -n 'Subcircuit summary' $(REP)/lvs.rpt | tail -1 | cut -d: -f1),\$$p" $(REP)/lvs.rpt | head -80; \
	  grep -A1 '^Final result' $(REP)/lvs.rpt; } > $(REP)/lvs.summary
lec:
	yosys -q -l $(OUT)/lec.log -c signoff/lec.tcl > /dev/null 2>&1
	yosys-abc -c "read_aiger $(OUT)/lec.aig; print_stats; iprove" | sed 's/\x1b\[[0-9;]*m//g' > $(REP)/lec.rpt
	grep -q UNSATISFIABLE $(REP)/lec.rpt
signoff: rcx sta ir gds em pads render magic klayout_drc density antenna lvs lec

.PHONY: metrics all
metrics:
	python3 metrics.py $(RUN)
all: synth floorplan place cts route signoff metrics

SC_V := $(PDK_ROOT)/$(PDK)/libs.ref/$(SCL)/verilog
.PRECIOUS: $(OUT)/primitives_%.v
# simulation copies of the cell primitives: every flop starts at 0 or at 1
$(OUT)/primitives_%.v:
	sed "s/^table$$/initial Q = 1'b$*;\ntable/" $(SC_V)/primitives.v > $@

# the synthesized netlist with functional cell models, flops starting at 0 (gls0) and at 1 (gls1)
.PHONY: gls gls0 gls1
gls: gls0 gls1
gls0 gls1: gls%: fw $(OUT)/primitives_%.v
	iverilog -g2012 -s tb_soc -DGLS -DFUNCTIONAL -o $(OUT)/tb_$@ \
	  tb/tb_soc.v tb/spi_flash.v $(SRAM_V) tb/sdram_model.v \
	  $(OUT)/primitives_$*.v $(SC_V)/$(SCL).v $(OUT)/chip_top.v $(IO_V)
	vvp -n $(OUT)/tb_$@ +progress=$(OUT)/$@.time | sed 's/^/$@: /'

# the routed netlist with the cell and pad timing models and the tt delays from signoff STA; the SRAMs read with
# their largest clock-to-Q delay
.PHONY: gls_sdf
gls_sdf: fw $(OUT)/primitives_0.v
	python3 sta/sdf_iverilog.py $(OUT)/chip_top.sdf $(OUT)/chip_top_iverilog.sdf $(SRAM_V) $(OUT)/sram_gls.v \
	  $(SC_V)/$(SCL).v $(OUT)/cells_gls.v
	iverilog -g2012 -gspecify -ginterconnect -s tb_soc -DGLS -DSDF='"$(OUT)/chip_top_iverilog.sdf"' \
	  -o $(OUT)/tb_gls_sdf tb/tb_soc.v tb/spi_flash.v $(OUT)/sram_gls.v tb/sdram_model.v \
	  $(OUT)/primitives_0.v $(OUT)/cells_gls.v $(OUT)/chip_top.final.v $(IO_V)
	vvp -n -l $(OUT)/gls_sdf.log $(OUT)/tb_gls_sdf +progress=$(OUT)/gls_sdf.time $(SIMARGS)
	! grep -q "SDF ERROR" $(OUT)/gls_sdf.log
