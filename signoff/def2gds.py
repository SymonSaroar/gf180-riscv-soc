# KLayout: DEF + cell GDS -> final GDS with the PDK seal ring. Run: klayout -b -r signoff/def2gds.py
import glob
import os
import re
import sys
import pya

pdk = os.environ["PDK_ROOT"] + "/" + os.environ["PDK"]
scl = os.environ["SCL"]
out = os.environ["OUT"]
ref = pdk + "/libs.ref"
sram = "gf180mcu_fd_ip_sram__sram512x8m8wm1"

tech = pya.Technology()
tech.load(pdk + "/libs.tech/klayout/tech/gf180mcu.lyt")
opt = tech.load_layout_options
cfg = opt.lefdef_config
cfg.map_file = pdk + "/libs.tech/klayout/tech/gf180mcu.map"
cfg.lef_files = ([f"{ref}/{scl}/techlef/{scl}__nom.tlef", f"{ref}/{scl}/lef/{scl}.lef",
                  f"{ref}/gf180mcu_fd_ip_sram/lef/{sram}.lef"]
                 + sorted(glob.glob(ref + "/gf180mcu_fd_io/lef/gf180mcu_fd_io__*.lef")) + sorted(os.path.abspath(f) for f in glob.glob("ip/*/lef/*.lef")))
cfg.produce_pin_names = True

ly = pya.Layout()
ly.read(out + "/chip_top.def", opt)
top = ly.cell("chip_top")
for c in ly.each_cell():
    if c.cell_index() != top.cell_index() and not c.name.startswith("VIA"):
        c.clear()
for g in [f"{ref}/{scl}/gds/{scl}.gds", f"{ref}/gf180mcu_fd_ip_sram/gds/{sram}.gds",
          ref + "/gf180mcu_fd_io/gds/gf180mcu_fd_io.gds", ref + "/gf180mcu_fd_io/gds/gf180mcu_ef_io.gds"] + sorted(os.path.abspath(f) for f in glob.glob("ip/*/gds/*.gds")):
    ly.read(g)

# every cell the chip places has layout: a cell read only from its LEF would reach the fab empty
empty = sorted({i.cell.name for i in top.each_inst() if i.cell.bbox().empty()})
if empty:
    raise SystemExit("cells without layout: " + " ".join(empty))

# GF180 seal ring from the PDK's PCell library, its outer edge on the die edge
sys.path.insert(1, pdk + "/libs.tech/klayout/tech/pymacros")
from sealring_cells import gf180mcu_sealring
gf180mcu_sealring()
d = open(out + "/chip_top.def").read()
u = int(re.search(r"UNITS DISTANCE MICRONS (\d+)", d).group(1))
w, h = (int(v) / u for v in re.search(r"DIEAREA \( 0 0 \) \( (\d+) (\d+) \)", d).groups())
seal = ly.create_cell("sealring", "gf180mcu_sealring", {"w": w, "h": h})
static = ly.convert_cell_to_static(seal.cell_index())
ly.delete_cell(seal.cell_index())
ly.rename_cell(static, "sealring")
top.insert(pya.CellInstArray(static, pya.Trans()))

final = pya.Layout()
final.dbu = 0.001
final.create_cell("chip_top").copy_tree(top)
o = pya.SaveLayoutOptions()
o.write_context_info = False
final.write(out + "/chip_top.nofill.gds", o)
