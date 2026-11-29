// tb_top: clock, active-low reset, the axi_lite_regs DUT on one axi_lite_if,
// optional waveform dump, and run_test().
module tb_top;

  import uvm_pkg::*;
  import axi_lite_pkg::*;

  logic aclk    = 1'b0;
  logic aresetn = 1'b0;

  always #5ns aclk = ~aclk;  // 100 MHz

  initial begin
    repeat (5) @(posedge aclk);
    aresetn <= 1'b1;
  end

  axi_lite_if axi (.aclk(aclk), .aresetn(aresetn));

  logic [31:0] ctrl;

  axi_lite_regs #(
    .ADDR_W   (8),
    .ID_VALUE (ID_VALUE)
  ) dut (
    .aclk      (aclk),
    .aresetn   (aresetn),
    .s_awaddr  (axi.awaddr[7:0]),
    .s_awprot  (axi.awprot),
    .s_awvalid (axi.awvalid),
    .s_awready (axi.awready),
    .s_wdata   (axi.wdata),
    .s_wstrb   (axi.wstrb),
    .s_wvalid  (axi.wvalid),
    .s_wready  (axi.wready),
    .s_bresp   (axi.bresp),
    .s_bvalid  (axi.bvalid),
    .s_bready  (axi.bready),
    .s_araddr  (axi.araddr[7:0]),
    .s_arprot  (axi.arprot),
    .s_arvalid (axi.arvalid),
    .s_arready (axi.arready),
    .s_rdata   (axi.rdata),
    .s_rresp   (axi.rresp),
    .s_rvalid  (axi.rvalid),
    .s_rready  (axi.rready),
    .ctrl_o    (ctrl)
  );

  // Waveforms: run with +WAVES (make run WAVES=1), then open waves.fst.
  initial begin
    if ($test$plusargs("WAVES")) begin
      $dumpfile("waves.fst");
      $dumpvars(0, tb_top);
    end
  end

  initial begin
    uvm_config_db#(virtual axi_lite_if)::set(null, "uvm_test_top.*", "vif", axi);
    uvm_root::get().set_timeout(1ms, 1);
    run_test();
  end

endmodule
