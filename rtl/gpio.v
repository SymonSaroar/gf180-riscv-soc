// GPIO. Regs: 0x0 OUT, 0x4 IN, 0x8 OE, 0xC ALT. An ALT bit hands its pin's output and enable to alt_out/alt_oe.
module gpio (
  input             clk,
  input             rst,
  input             psel,
  input             penable,
  input             pwrite,
  input       [3:2] paddr,
  input      [31:0] pwdata,
  output reg [31:0] prdata,
  input       [7:0] gpio_in,
  output      [7:0] gpio_out,
  output      [7:0] gpio_oe,
  input       [7:0] alt_out,
  input       [7:0] alt_oe
);
  reg  [7:0] out, oe, alt, s1, s2;
  wire wr = psel && penable && pwrite;
  assign gpio_out = (alt & alt_out) | (~alt & out);
  assign gpio_oe  = (alt & alt_oe)  | (~alt & oe);

  always @* case (paddr)
    2'd0:    prdata = {24'b0, out};
    2'd1:    prdata = {24'b0, s2};
    2'd2:    prdata = {24'b0, oe};
    default: prdata = {24'b0, alt};
  endcase

  always @(posedge clk) begin
    s1 <= gpio_in;
    s2 <= s1;
    if (rst) begin
      out <= 8'b0;
      oe  <= 8'b0;
      alt <= 8'b0;
    end else if (wr) begin
      if (paddr == 2'd0) out <= pwdata[7:0];
      if (paddr == 2'd2) oe  <= pwdata[7:0];
      if (paddr == 2'd3) alt <= pwdata[7:0];
    end
  end
endmodule
