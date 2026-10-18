// AXI4-Lite bus as seen by the testbench (32-bit address, 32-bit data).
interface axi_lite_if (input logic aclk, input logic aresetn);

  logic [31:0] awaddr;
  logic [2:0]  awprot;
  logic        awvalid;
  logic        awready;

  logic [31:0] wdata;
  logic [3:0]  wstrb;
  logic        wvalid;
  logic        wready;

  logic [1:0]  bresp;
  logic        bvalid;
  logic        bready;

  logic [31:0] araddr;
  logic [2:0]  arprot;
  logic        arvalid;
  logic        arready;

  logic [31:0] rdata;
  logic [1:0]  rresp;
  logic        rvalid;
  logic        rready;

  // Master driver: drives on the clock edge, samples just before it.
  clocking drv_cb @(posedge aclk);
    output awaddr, awprot, awvalid;
    input  awready;
    output wdata, wstrb, wvalid;
    input  wready;
    input  bresp, bvalid;
    output bready;
    output araddr, arprot, arvalid;
    input  arready;
    input  rdata, rresp, rvalid;
    output rready;
  endclocking

  // Passive monitor: samples everything.
  clocking mon_cb @(posedge aclk);
    input awaddr, awprot, awvalid, awready;
    input wdata, wstrb, wvalid, wready;
    input bresp, bvalid, bready;
    input araddr, arprot, arvalid, arready;
    input rdata, rresp, rvalid, rready;
  endclocking

  // ---------------------------------------------------------------------------
  // Protocol checks (AXI spec A3.2.1): once VALID is asserted it must stay high,
  // with a stable payload, until the handshake completes.
  // ---------------------------------------------------------------------------
  a_aw_stable: assert property (@(posedge aclk) disable iff (!aresetn)
      awvalid && !awready |=> awvalid && $stable(awaddr) && $stable(awprot))
    else $error("AXI protocol: AWVALID dropped or AW payload changed before AWREADY");

  a_w_stable: assert property (@(posedge aclk) disable iff (!aresetn)
      wvalid && !wready |=> wvalid && $stable(wdata) && $stable(wstrb))
    else $error("AXI protocol: WVALID dropped or W payload changed before WREADY");

  a_b_stable: assert property (@(posedge aclk) disable iff (!aresetn)
      bvalid && !bready |=> bvalid && $stable(bresp))
    else $error("AXI protocol: BVALID dropped or BRESP changed before BREADY");

  a_ar_stable: assert property (@(posedge aclk) disable iff (!aresetn)
      arvalid && !arready |=> arvalid && $stable(araddr) && $stable(arprot))
    else $error("AXI protocol: ARVALID dropped or AR payload changed before ARREADY");

  a_r_stable: assert property (@(posedge aclk) disable iff (!aresetn)
      rvalid && !rready |=> rvalid && $stable(rdata) && $stable(rresp))
    else $error("AXI protocol: RVALID dropped or R payload changed before RREADY");

endinterface
