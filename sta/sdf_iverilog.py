# SDF and SRAM model for iverilog. Its annotator stops on interconnects to chip ports, so those are dropped, and the
# empty typical values take the min-max value. iverilog cannot elaborate the SRAM model's conditional edge paths, so
# the SRAM cells leave the SDF and a copy of the model without its specify block drives Q with the largest
# clock-to-Q delay in the SDF. IEEE 1364 allows ifnone only on simple paths, so iverilog drops the cell library's
# ifnone edge paths, the only xor and mux-select paths; the cell copy keeps them as unconditional edge paths.
# Usage: python3 sta/sdf_iverilog.py <sdf> <out sdf> <sram model> <out sram model> <cell model> <out cell model>
import re, sys

src, dst, model, model_out, lib, lib_out = sys.argv[1:7]
cells = re.split(r"(?=\n \(CELL\n)", open(src).read())
out, ta, ic = [cells[0]], 0.0, 0
for c in cells[1:]:
    if "gf180mcu_fd_ip_sram__" in c:
        ta = max([ta] + [float(v) for v in re.findall(r"\(IOPATH CLK Q\[\d+\] \((-?[\d.]+)::", c) +
                 re.findall(r"\(IOPATH CLK Q\[\d+\] \(\S+\) \((-?[\d.]+)::", c)])
        continue
    lines = []
    for line in c.split("\n"):
        m = re.match(r"\s*\(INTERCONNECT (\S+) (\S+) ", line)
        if m and ("/" not in m.group(1) or "/" not in m.group(2)):
            ic += 1
            continue
        lines.append(line)
    out.append("\n".join(lines))
s = "".join(out)
if not s.rstrip().endswith(")"):
    s += ")\n"
open(dst, "w").write(re.sub(r"(-?[\d.]+)::(-?[\d.]+)", r"\1:\1:\2", s))

# the model's timescale is 1 ps; its behavioural code keeps the specify block's Tdly
m = open(model).read()
tdly = re.search(r"specparam Tdly\s*=\s*(\d+)", m)
m = re.sub(r"\nspecify\n.*?\nendspecify", f"\nlocalparam Tdly = {tdly and tdly[1]};", m, flags=re.S)
m = m.replace("assign Q = qo_reg;", f"assign #{round(ta * 1000)} Q = qo_reg;")
assert ta > 0 and tdly and "endspecify" not in m and "assign #" in m, "SRAM delay or model edit not found"
open(model_out, "w").write(m)

c, n = re.subn(r"ifnone(?=(?:\s*//[^\n]*)*\s*\((?:pos|neg)edge)", "", open(lib).read())
assert n, "no ifnone edge paths found"
open(lib_out, "w").write(c)
print(f"{dst}: dropped {ic} interconnect entries to chip ports and the SRAM cells; {model_out}: Q after {ta:.4f} ns; "
      f"{lib_out}: {n} ifnone edge paths made unconditional")
