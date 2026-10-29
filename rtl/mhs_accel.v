// Machine-health accelerator: AXI4-Lite slave in a 64 KB window, interrupt, sensor pins on GPIO alternate functions.
// This version answers ID (0x0, "MHS1"), reads 0 elsewhere, ignores writes, and leaves the sensor pins idle.
module mhs_accel (
  input             clk,
  input             rst,
  input      [15:0] awaddr,
  input             awvalid,
  output            awready,
  input      [31:0] wdata,
  input       [3:0] wstrb,
  input             wvalid,
  output            wready,
  output reg        bvalid,
  input             bready,
  input      [15:0] araddr,
  input             arvalid,
  output            arready,
  output reg [31:0] rdata,
  output reg        rvalid,
  input             rready,
  output            irq,
  output            spi_sclk,
  output            spi_mosi,
  input             spi_miso,
  output            spi_cs_n,
  output            pdm_clk,
  input             pdm_dat,
  input             sensor_int
);
  wire wr = awvalid && wvalid && !bvalid;
  wire rd = arvalid && !rvalid;
  assign awready = wr;
  assign wready  = wr;
  assign arready = rd;

  always @(posedge clk)
    if (rst) begin
      bvalid <= 1'b0;
      rvalid <= 1'b0;
      rdata  <= 32'b0;
    end else begin
      bvalid <= wr || (bvalid && !bready);
      if (rd) rdata <= araddr[15:2] == 14'd0 ? 32'h4d48_5331 : 32'b0;
      rvalid <= rd || (rvalid && !rready);
    end

  assign irq      = 1'b0;
  assign spi_sclk = 1'b0;
  assign spi_mosi = 1'b0;
  assign spi_cs_n = 1'b1;
  assign pdm_clk  = 1'b0;
endmodule
