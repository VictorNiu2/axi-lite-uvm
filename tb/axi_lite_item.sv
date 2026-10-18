// One AXI4-Lite read or write, plus handshake timing knobs for the driver.
class axi_lite_item extends uvm_sequence_item;

  rand axi_op_e      op;
  rand bit [31:0]    addr;
  rand bit [31:0]    data;   // write data, or read data once the read completes
  rand bit [3:0]     strb;   // writes only
  rand bit [2:0]     prot;
  axi_resp_e         resp;   // filled in by the driver / monitor

  // Clock cycles the driver waits before asserting each VALID / READY.
  rand int unsigned  aw_delay;
  rand int unsigned  w_delay;
  rand int unsigned  b_delay;
  rand int unsigned  ar_delay;
  rand int unsigned  r_delay;

  // Addresses are word-aligned within the 8 bits the DUT decodes. They are built
  // from a word index because Verilator 5.052 mis-solves a ranged dist on addr
  // combined with an alignment constraint; a dist on an otherwise
  // unconstrained index works.
  rand bit [5:0]     word;
  constraint c_addr { addr == {24'h0, word, 2'b00}; }

  constraint c_read_strb { op == AXI_READ -> strb == 4'h0; }

  // Weightings for random traffic. Directed stimulus turns these off with
  // disable_dist() so they cannot fight with inline constraints.
  constraint c_addr_dist {
    word dist { [0 : NUM_REGS - 1] :/ 80, [NUM_REGS : 63] :/ 20 };
  }
  constraint c_strb_dist {
    op == AXI_WRITE -> strb dist { 4'hF := 60, [4'h0 : 4'hE] :/ 40 };
  }

  constraint c_delays {
    soft aw_delay inside {[0:3]};
    soft w_delay  inside {[0:3]};
    soft b_delay  inside {[0:3]};
    soft ar_delay inside {[0:3]};
    soft r_delay  inside {[0:3]};
  }

  `uvm_object_utils(axi_lite_item)

  function new(string name = "axi_lite_item");
    super.new(name);
  endfunction

  function void disable_dist();
    c_addr_dist.constraint_mode(0);
    c_strb_dist.constraint_mode(0);
  endfunction

  virtual function string convert2string();
    if (op == AXI_WRITE)
      return $sformatf("WRITE addr=0x%02h data=0x%08h strb=%04b resp=%s",
                       addr, data, strb, resp.name());
    return $sformatf("READ  addr=0x%02h data=0x%08h           resp=%s",
                     addr, data, resp.name());
  endfunction

endclass
