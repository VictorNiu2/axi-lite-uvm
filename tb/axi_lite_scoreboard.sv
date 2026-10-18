// Predicts every response from a reference model of the register map and
// compares it with what the monitor saw on the bus.
class axi_lite_scoreboard extends uvm_subscriber #(axi_lite_item);

  `uvm_component_utils(axi_lite_scoreboard)

  protected bit [31:0] model [NUM_REGS];
  protected int        num_checked;
  protected int        num_failed;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    reset_model();
  endfunction

  function void reset_model();
    foreach (model[i]) model[i] = '0;
    model[ADDR_ID >> 2] = ID_VALUE;
  endfunction

  virtual function void write(axi_lite_item t);
    int unsigned idx = t.addr[7:2];
    bit          mapped = (idx < NUM_REGS);

    num_checked++;
    if (t.op == AXI_WRITE) check_write(t, idx, mapped);
    else                   check_read(t, idx, mapped);
  endfunction

  protected function void check_write(axi_lite_item t, int unsigned idx, bit mapped);
    axi_resp_e exp_resp;
    if (!mapped)                    exp_resp = AXI_DECERR;
    else if (idx == ADDR_ID >> 2)   exp_resp = AXI_SLVERR;
    else                            exp_resp = AXI_OKAY;

    if (t.resp != exp_resp) begin
      num_failed++;
      `uvm_error("SCB", $sformatf("%s : expected resp %s", t.convert2string(), exp_resp.name()))
      return;
    end

    if (exp_resp == AXI_OKAY)
      for (int b = 0; b < 4; b++)
        if (t.strb[b]) model[idx][8*b +: 8] = t.data[8*b +: 8];
  endfunction

  protected function void check_read(axi_lite_item t, int unsigned idx, bit mapped);
    axi_resp_e exp_resp = mapped ? AXI_OKAY : AXI_DECERR;

    if (t.resp != exp_resp) begin
      num_failed++;
      `uvm_error("SCB", $sformatf("%s : expected resp %s", t.convert2string(), exp_resp.name()))
    end else if (mapped && t.data != model[idx]) begin
      num_failed++;
      `uvm_error("SCB", $sformatf("%s : expected data 0x%08h", t.convert2string(), model[idx]))
    end
  endfunction

  virtual function void report_phase(uvm_phase phase);
    `uvm_info("SCB", $sformatf("checked %0d transactions, %0d mismatches",
                               num_checked, num_failed), UVM_NONE)
    if (num_checked == 0)
      `uvm_error("SCB", "no transactions were checked")
  endfunction

endclass
