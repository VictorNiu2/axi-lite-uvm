// Passive AXI4-Lite monitor. Reconstructs complete transactions from channel
// handshakes and publishes them on an analysis port. It never looks at the
// driver, so it also works on a bus driven by real RTL.
class axi_lite_monitor extends uvm_monitor;

  `uvm_component_utils(axi_lite_monitor)

  virtual axi_lite_if                   vif;
  uvm_analysis_port #(axi_lite_item)    ap;

  // Handshaked address/data waiting for their response.
  protected bit [31:0] aw_addr_q[$];
  protected bit [2:0]  aw_prot_q[$];
  protected bit [31:0] w_data_q[$];
  protected bit [3:0]  w_strb_q[$];
  protected bit [31:0] ar_addr_q[$];
  protected bit [2:0]  ar_prot_q[$];

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual axi_lite_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual axi_lite_if not set for monitor")
  endfunction

  virtual task run_phase(uvm_phase phase);
    forever begin
      @(vif.mon_cb);
      if (vif.aresetn !== 1'b1) begin
        flush();
        continue;
      end
      sample_write_channels();
      sample_read_channels();
    end
  endtask

  protected function void flush();
    aw_addr_q.delete(); aw_prot_q.delete();
    w_data_q.delete();  w_strb_q.delete();
    ar_addr_q.delete(); ar_prot_q.delete();
  endfunction

  protected function void sample_write_channels();
    if (vif.mon_cb.awvalid && vif.mon_cb.awready) begin
      aw_addr_q.push_back(vif.mon_cb.awaddr);
      aw_prot_q.push_back(vif.mon_cb.awprot);
    end
    if (vif.mon_cb.wvalid && vif.mon_cb.wready) begin
      w_data_q.push_back(vif.mon_cb.wdata);
      w_strb_q.push_back(vif.mon_cb.wstrb);
    end
    if (vif.mon_cb.bvalid && vif.mon_cb.bready) begin
      axi_lite_item t;
      if (aw_addr_q.size() == 0 || w_data_q.size() == 0) begin
        `uvm_error("MON", "B handshake without a preceding AW and W handshake")
        return;
      end
      t = axi_lite_item::type_id::create("wr_tr");
      t.op   = AXI_WRITE;
      t.addr = aw_addr_q.pop_front();
      t.prot = aw_prot_q.pop_front();
      t.data = w_data_q.pop_front();
      t.strb = w_strb_q.pop_front();
      t.resp = axi_resp_e'(vif.mon_cb.bresp);
      `uvm_info("MON", t.convert2string(), UVM_MEDIUM)
      ap.write(t);
    end
  endfunction

  protected function void sample_read_channels();
    if (vif.mon_cb.arvalid && vif.mon_cb.arready) begin
      ar_addr_q.push_back(vif.mon_cb.araddr);
      ar_prot_q.push_back(vif.mon_cb.arprot);
    end
    if (vif.mon_cb.rvalid && vif.mon_cb.rready) begin
      axi_lite_item t;
      if (ar_addr_q.size() == 0) begin
        `uvm_error("MON", "R handshake without a preceding AR handshake")
        return;
      end
      t = axi_lite_item::type_id::create("rd_tr");
      t.op   = AXI_READ;
      t.addr = ar_addr_q.pop_front();
      t.prot = ar_prot_q.pop_front();
      t.data = vif.mon_cb.rdata;
      t.strb = '0;
      t.resp = axi_resp_e'(vif.mon_cb.rresp);
      `uvm_info("MON", t.convert2string(), UVM_MEDIUM)
      ap.write(t);
    end
  endfunction

endclass
