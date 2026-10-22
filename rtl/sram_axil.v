// 2 KB SRAM shared by an AXI4-Lite slave and instruction fetch. A bus access takes the port;
// the fetch in that cycle returns with i_valid low.
module sram_axil (
  input         clk,
  input         rst,
  input  [31:0] awaddr,
  input         awvalid,
  output        awready,
  input  [31:0] wdata,
  input   [3:0] wstrb,
  input         wvalid,
  output        wready,
  output reg    bvalid,
  input         bready,
  input  [31:0] araddr,
  input         arvalid,
  output        arready,
  output [31:0] rdata,
  output reg    rvalid,
  input         rready,
  input  [31:0] i_addr,
  output [31:0] i_rdata,
  output reg    i_valid       // i_rdata holds the word at the previous i_addr
);
  reg  [8:0] ra;
  wire       wr  = awvalid && wvalid && !bvalid;
  wire       rd  = arvalid && !rvalid;
  wire       hold = rvalid && !rready;        // read again so dout stays valid
  wire       bus  = wr || rd || hold;
  assign awready = wr;
  assign wready  = wr;
  assign arready = rd;
  assign i_rdata = rdata;

  always @(posedge clk) begin
    i_valid <= !rst && !bus;
    if (rst) begin
      rvalid <= 1'b0;
      bvalid <= 1'b0;
    end else begin
      if (rd) ra <= araddr[10:2];
      rvalid <= rd || hold;
      bvalid <= wr || (bvalid && !bready);
    end
  end

  sram_2k mem (
    .clk  (clk),
    .cen  (rst),
    .we   (wr ? wstrb : 4'b0),
    .addr (wr ? awaddr[10:2] : rd ? araddr[10:2] : hold ? ra : i_addr[10:2]),
    .din  (wdata),
    .dout (rdata)
  );
endmodule
