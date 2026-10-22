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
  genvar i;
  generate
    for (i = 0; i < 4; i = i + 1) begin : lane
      gf180mcu_fd_ip_sram__sram512x8m8wm1 mem (
        .CLK  (clk),
        .CEN  (cen),
        .GWEN (~|we),
        .WEN  ({8{~we[i]}}),
        .A    (addr),
        .D    (din[i*8 +: 8]),
        .Q    (dout[i*8 +: 8])
      );
    end
  endgenerate
endmodule
