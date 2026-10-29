// 2 KB single-port SRAM, 512 x 32, from four GF180 512 x 8 macros, one per byte lane.
// With cen low, a cycle reads addr (dout valid after the clock edge) or, if any we bit is set, writes those lanes.
// dout holds while cen is high or during a write.
module sram_2k (
  input         clk,
  input         cen,
  input   [3:0] we,
  input   [8:0] addr,
  input  [31:0] din,
  output [31:0] dout
);
  wire gwen = ~|we;
  gf180mcu_fd_ip_sram__sram512x8m8wm1 lane0 (.CLK(clk), .CEN(cen), .GWEN(gwen), .WEN({8{~we[0]}}), .A(addr), .D(din[7:0]),   .Q(dout[7:0]));
  gf180mcu_fd_ip_sram__sram512x8m8wm1 lane1 (.CLK(clk), .CEN(cen), .GWEN(gwen), .WEN({8{~we[1]}}), .A(addr), .D(din[15:8]),  .Q(dout[15:8]));
  gf180mcu_fd_ip_sram__sram512x8m8wm1 lane2 (.CLK(clk), .CEN(cen), .GWEN(gwen), .WEN({8{~we[2]}}), .A(addr), .D(din[23:16]), .Q(dout[23:16]));
  gf180mcu_fd_ip_sram__sram512x8m8wm1 lane3 (.CLK(clk), .CEN(cen), .GWEN(gwen), .WEN({8{~we[3]}}), .A(addr), .D(din[31:24]), .Q(dout[31:24]));
endmodule
