# KLayout: render the final GDS to a PNG. Run: klayout -b -r signoff/render.py
import os
import pya

out = os.environ["OUT"]
layers = [("Poly2", "30/0", 0x9e9e9e), ("Metal1", "34/0", 0x2f6fdf), ("Metal2", "36/0", 0xd23fd2),
          ("Metal3", "42/0", 0x1fb5a8), ("Metal4", "46/0", 0xd6a51c), ("Metal5", "81/0", 0xe0582a)]

view = pya.LayoutView()
view.load_layout(out + "/chip_top.gds", False)
view.clear_layers()
for name, src, color in layers:
    lp = pya.LayerPropertiesNode()
    lp.name, lp.source = name, src + "@1"
    lp.fill_color = lp.frame_color = color
    lp.dither_pattern = 5
    lp.width = 0
    view.insert_layer(view.end_layers(), lp)
view.max_hier()
view.set_config("background-color", "#101418")
# the drawn layers only
ly = view.cellview(0).layout()
box = pya.DBox()
for name, src, color in layers:
    box += ly.top_cell().dbbox_per_layer(ly.layer(*map(int, src.split("/"))))
view.save_image_with_options(os.environ["REP"] + "/layout.png", 1080, 1400, 0, 0, 0, box.enlarged(20, 20), False)
