// AXI4-Lite master driver. Completes one transaction at a time and writes the
// response (and read data) back into the item before item_done().
class axi_lite_driver extends uvm_driver #(axi_lite_item);

  `uvm_component_utils(axi_lite_driver)

  virtual axi_lite_if vif;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual axi_lite_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual axi_lite_if not set for driver")
  endfunction

  virtual task run_phase(uvm_phase phase);
    idle_bus();
    wait (vif.aresetn === 1'b1);
    @(vif.drv_cb);
    forever begin
      seq_item_port.get_next_item(req);
      if (req.op == AXI_WRITE) do_write(req);
      else                     do_read(req);
      `uvm_info("DRV", req.convert2string(), UVM_HIGH)
      seq_item_port.item_done();
    end
  endtask

  protected function void idle_bus();
    vif.awvalid = 1'b0;
    vif.wvalid  = 1'b0;
    vif.bready  = 1'b0;
    vif.arvalid = 1'b0;
    vif.rready  = 1'b0;
    vif.awaddr  = '0;
    vif.awprot  = '0;
    vif.wdata   = '0;
    vif.wstrb   = '0;
    vif.araddr  = '0;
    vif.arprot  = '0;
  endfunction

  // AW and W are driven concurrently with independent delays, so the DUT sees
  // address-first, data-first and simultaneous arrivals.
  protected task do_write(axi_lite_item t);
    fork
      begin
        repeat (t.aw_delay) @(vif.drv_cb);
        vif.drv_cb.awaddr  <= t.addr;
        vif.drv_cb.awprot  <= t.prot;
        vif.drv_cb.awvalid <= 1'b1;
        do @(vif.drv_cb); while (!vif.drv_cb.awready);
        vif.drv_cb.awvalid <= 1'b0;
      end
      begin
        repeat (t.w_delay) @(vif.drv_cb);
        vif.drv_cb.wdata  <= t.data;
        vif.drv_cb.wstrb  <= t.strb;
        vif.drv_cb.wvalid <= 1'b1;
        do @(vif.drv_cb); while (!vif.drv_cb.wready);
        vif.drv_cb.wvalid <= 1'b0;
      end
    join

    repeat (t.b_delay) @(vif.drv_cb);
    vif.drv_cb.bready <= 1'b1;
    do @(vif.drv_cb); while (!vif.drv_cb.bvalid);
    t.resp = axi_resp_e'(vif.drv_cb.bresp);
    vif.drv_cb.bready <= 1'b0;
  endtask

  protected task do_read(axi_lite_item t);
    repeat (t.ar_delay) @(vif.drv_cb);
    vif.drv_cb.araddr  <= t.addr;
    vif.drv_cb.arprot  <= t.prot;
    vif.drv_cb.arvalid <= 1'b1;
    do @(vif.drv_cb); while (!vif.drv_cb.arready);
    vif.drv_cb.arvalid <= 1'b0;

    repeat (t.r_delay) @(vif.drv_cb);
    vif.drv_cb.rready <= 1'b1;
    do @(vif.drv_cb); while (!vif.drv_cb.rvalid);
    t.data = vif.drv_cb.rdata;
    t.resp = axi_resp_e'(vif.drv_cb.rresp);
    vif.drv_cb.rready <= 1'b0;
  endtask

endclass
