# Bond pad list: every pad opening with its pin or supply, numbered counter-clockwise from the south-west corner.
import glob, os, re
import pya

pdk = os.environ["PDK_ROOT"] + "/" + os.environ["PDK"]
out, rep = os.environ["OUT"], os.environ["REP"]
size = {}
for f in glob.glob(pdk + "/libs.ref/gf180mcu_fd_io/lef/gf180mcu_fd_io__*.lef"):
    for m in re.findall(r"MACRO (\S+)\s.*?SIZE ([\d.]+) BY ([\d.]+)", open(f).read(), re.S):
        size[m[0]] = (float(m[1]), float(m[2]))
supply = {"dvdd": ("DVDD", "3.3 V supply"), "dvss": ("DVSS", "ground")}

d = open(out + "/chip_top.def").read()
u = int(re.search(r"UNITS DISTANCE MICRONS (\d+)", d)[1])
w, h = (int(v) / u for v in re.search(r"DIEAREA \( 0 0 \) \( (\d+) (\d+) \)", d).groups())
pin = {inst: name.replace("\\", "") for name, inst in re.findall(r"\( PIN (\S+) \) \( (p_\S+) PAD \)", d)}
direction = {n.replace("\\", ""): v.lower() for n, v in re.findall(r"- (\S+) \+ NET \S+ (?:\+ SPECIAL )?\+ DIRECTION (\w+)", d)}
inst = {}
for name, master, x, y in re.findall(r"- (\S+) (gf180mcu_fd_io__\S+) \+ FIXED \( (-?\d+) (-?\d+) \)", d):
    inst[round(int(x) * 1000 / u), round(int(y) * 1000 / u)] = name

ly = pya.Layout()
ly.read(out + "/chip_top.gds")
top = ly.cell("chip_top")
opening = ly.find_layer(37, 0)
rows = []
for i in top.each_inst():
    if not i.cell.name.startswith("gf180mcu_fd_io__"):
        continue
    reg = pya.Region(i.cell.begin_shapes_rec(opening)).transformed(i.cplx_trans).merged()
    if reg.is_empty():
        continue
    box = pya.DBox(0, 0, *size[i.cell.name]).transformed(i.dcplx_trans)
    name = inst[round(box.left * 1000), round(box.bottom * 1000)]
    b = reg.bbox().to_dtype(ly.dbu)
    c = b.center()
    side = min((c.y, "south"), (w - c.x, "east"), (h - c.y, "north"), (c.x, "west"))[1]
    if name in pin:
        net, kind = pin[name], direction[pin[name]]
    else:
        net, kind = supply[re.match(r"p_(dvdd|dvss)", name)[1]]
    order = {"south": c.x, "east": w + c.y, "north": 2 * w + h - c.x, "west": 2 * (w + h) - c.y}[side]
    rows.append((order, net, kind, side, c.x, c.y, b.width(), b.height(), i.cell.name))
rows.sort()
with open(rep + "/pads.csv", "w") as f:
    f.write("pad,net,type,side,x_um,y_um,opening_w_um,opening_h_um,cell\n")
    for n, (_, net, kind, side, x, y, ow, oh, cell) in enumerate(rows, 1):
        f.write(f"{n},{net},{kind},{side},{x:.3f},{y:.3f},{ow:.3f},{oh:.3f},{cell}\n")
print(len(rows), "pads")
