// Select a test at run time with +UVM_TESTNAME=<name>.

class axi_lite_base_test extends uvm_test;

  `uvm_component_utils(axi_lite_base_test)

  axi_lite_env env;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = axi_lite_env::type_id::create("env", this);
  endfunction

  virtual task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    run_seqs();
    #50ns;  // let the monitor publish the final response
    phase.drop_objection(this);
  endtask

  // Tests override this to start their sequences.
  virtual task run_seqs();
  endtask

  virtual function void report_phase(uvm_phase phase);
    uvm_report_server srv = uvm_report_server::get_server();
    int errors = srv.get_severity_count(UVM_ERROR) + srv.get_severity_count(UVM_FATAL);
    if (errors == 0) `uvm_info("RESULT", "** TEST PASSED **", UVM_NONE)
    else             `uvm_info("RESULT", $sformatf("** TEST FAILED ** (%0d errors)", errors), UVM_NONE)
  endfunction

endclass

class axi_lite_smoke_test extends axi_lite_base_test;
  `uvm_component_utils(axi_lite_smoke_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  virtual task run_seqs();
    axi_lite_reset_seq reset_seq = axi_lite_reset_seq::type_id::create("reset_seq");
    axi_lite_rw_seq    rw_seq    = axi_lite_rw_seq::type_id::create("rw_seq");
    reset_seq.start(env.agent.sqr);
    rw_seq.start(env.agent.sqr);
  endtask
endclass

class axi_lite_strobe_test extends axi_lite_base_test;
  `uvm_component_utils(axi_lite_strobe_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  virtual task run_seqs();
    axi_lite_strobe_seq seq = axi_lite_strobe_seq::type_id::create("seq");
    seq.start(env.agent.sqr);
  endtask
endclass

class axi_lite_error_test extends axi_lite_base_test;
  `uvm_component_utils(axi_lite_error_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  virtual task run_seqs();
    axi_lite_error_seq seq = axi_lite_error_seq::type_id::create("seq");
    seq.start(env.agent.sqr);
  endtask
endclass

// +NUM_ITEMS=<n> sets the transaction count (default 500).
class axi_lite_random_test extends axi_lite_base_test;
  `uvm_component_utils(axi_lite_random_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  protected bit zero_delay = 0;

  virtual task run_seqs();
    axi_lite_reset_seq  reset_seq = axi_lite_reset_seq::type_id::create("reset_seq");
    axi_lite_random_seq rand_seq  = axi_lite_random_seq::type_id::create("rand_seq");
    int unsigned n = 500;
    void'($value$plusargs("NUM_ITEMS=%d", n));
    rand_seq.num_items  = n;
    rand_seq.zero_delay = zero_delay;
    reset_seq.start(env.agent.sqr);
    rand_seq.start(env.agent.sqr);
  endtask
endclass

// Random traffic with every VALID/READY asserted immediately.
class axi_lite_b2b_test extends axi_lite_random_test;
  `uvm_component_utils(axi_lite_b2b_test)
  function new(string name, uvm_component parent);
    super.new(name, parent);
    zero_delay = 1;
  endfunction
endclass
