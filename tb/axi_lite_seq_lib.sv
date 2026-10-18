// Sequences only generate stimulus; all checking happens in the scoreboard.

class axi_lite_base_seq extends uvm_sequence #(axi_lite_item);

  `uvm_object_utils(axi_lite_base_seq)

  function new(string name = "axi_lite_base_seq");
    super.new(name);
  endfunction

  protected task write_reg(bit [31:0] a, bit [31:0] d, bit [3:0] s = 4'hF);
    axi_lite_item t = axi_lite_item::type_id::create("t");
    t.disable_dist();
    start_item(t);
    if (!t.randomize() with { op == AXI_WRITE; addr == a; data == d; strb == s; })
      `uvm_fatal("RAND", "write item randomization failed")
    finish_item(t);
  endtask

  protected task read_reg(bit [31:0] a);
    axi_lite_item t = axi_lite_item::type_id::create("t");
    t.disable_dist();
    start_item(t);
    if (!t.randomize() with { op == AXI_READ; addr == a; })
      `uvm_fatal("RAND", "read item randomization failed")
    finish_item(t);
  endtask

endclass

// Read every mapped register straight out of reset.
class axi_lite_reset_seq extends axi_lite_base_seq;
  `uvm_object_utils(axi_lite_reset_seq)
  function new(string name = "axi_lite_reset_seq"); super.new(name); endfunction

  virtual task body();
    for (bit [31:0] a = ADDR_ID; a <= ADDR_LAST; a += 4)
      read_reg(a);
  endtask
endclass

// Full-word write then read-back of each RW register with corner and random data.
class axi_lite_rw_seq extends axi_lite_base_seq;
  `uvm_object_utils(axi_lite_rw_seq)
  function new(string name = "axi_lite_rw_seq"); super.new(name); endfunction

  virtual task body();
    bit [31:0] patterns[4] = '{32'hFFFF_FFFF, 32'h0000_0000, 32'hA5A5_5A5A, $urandom()};
    foreach (patterns[p])
      for (bit [31:0] a = ADDR_CTRL; a <= ADDR_LAST; a += 4) begin
        write_reg(a, patterns[p]);
        read_reg(a);
      end
  endtask
endclass

// Byte-lane writes: each single-byte strobe, an empty strobe, then read-back.
class axi_lite_strobe_seq extends axi_lite_base_seq;
  `uvm_object_utils(axi_lite_strobe_seq)
  function new(string name = "axi_lite_strobe_seq"); super.new(name); endfunction

  virtual task body();
    for (bit [31:0] a = ADDR_CTRL; a <= ADDR_LAST; a += 4) begin
      write_reg(a, 32'h0000_0000);
      for (int b = 0; b < 4; b++) begin
        write_reg(a, $urandom(), 4'(1 << b));
        read_reg(a);
      end
      write_reg(a, 32'hDEAD_BEEF, 4'h0);   // must not change the register
      read_reg(a);
      write_reg(a, $urandom(), 4'b0101);
      write_reg(a, $urandom(), 4'b1010);
      read_reg(a);
    end
  endtask
endclass

// Error responses: write to the read-only ID register and access unmapped space.
class axi_lite_error_seq extends axi_lite_base_seq;
  `uvm_object_utils(axi_lite_error_seq)
  function new(string name = "axi_lite_error_seq"); super.new(name); endfunction

  virtual task body();
    bit [31:0] unmapped[3] = '{ADDR_LAST + 4, 32'h40, 32'hFC};
    write_reg(ADDR_ID, 32'h1234_5678);     // SLVERR, ID must be unchanged
    read_reg(ADDR_ID);
    foreach (unmapped[i]) begin
      write_reg(unmapped[i], $urandom());  // DECERR
      read_reg(unmapped[i]);               // DECERR
    end
    read_reg(ADDR_ID);
  endtask
endclass

// Fully random traffic. zero_delay forces back-to-back handshakes.
class axi_lite_random_seq extends axi_lite_base_seq;
  `uvm_object_utils(axi_lite_random_seq)

  int unsigned num_items  = 200;
  bit          zero_delay = 0;

  function new(string name = "axi_lite_random_seq"); super.new(name); endfunction

  virtual task body();
    repeat (num_items) begin
      axi_lite_item t = axi_lite_item::type_id::create("t");
      start_item(t);
      if (zero_delay) begin
        if (!t.randomize() with { aw_delay == 0; w_delay == 0; b_delay == 0;
                                  ar_delay == 0; r_delay == 0; })
          `uvm_fatal("RAND", "random item randomization failed")
      end else if (!t.randomize()) begin
        `uvm_fatal("RAND", "random item randomization failed")
      end
      finish_item(t);
    end
  endtask
endclass
