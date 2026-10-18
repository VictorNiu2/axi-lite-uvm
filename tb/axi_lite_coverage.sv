// Functional coverage of observed transactions.
//
// The covergroup is the portable definition used by commercial simulators.
// Covergroups are parsed but not collected by Verilator (5.052), so the same
// bins are also counted by hand. Each run can dump its hit counts with
// +COV_FILE=<path>; scripts/cov_merge.py merges the dumps of a regression.
//
// Model (79 bins):
//   op               READ, WRITE
//   addr             id, ctrl, scratch0-3, unmapped_first (0x18),
//                    unmapped_mid (0x1C-0xF8), unmapped_last (0xFC)
//   resp             OKAY, SLVERR, DECERR             (EXOKAY illegal)
//   strb             none, full, byte0-3, other       (writes only)
//   op_x_resp        5 legal combinations             (READ x SLVERR illegal)
//   op_x_addr_x_resp the response the register map defines for every
//                    op/address bin; any other response is illegal
//   strb_x_reg       every strobe bin x every writable register (OKAY writes)
class axi_lite_coverage extends uvm_subscriber #(axi_lite_item);

  `uvm_component_utils(axi_lite_coverage)

  protected axi_lite_item t;

  covergroup cg;
    cp_op: coverpoint t.op;

    cp_addr: coverpoint t.addr[7:2] {
      bins id             = {0};
      bins ctrl           = {1};
      bins scratch[]      = {[2:5]};
      bins unmapped_first = {6};
      bins unmapped_mid   = {[7:62]};
      bins unmapped_last  = {63};
    }

    cp_resp: coverpoint t.resp {
      bins         okay   = {AXI_OKAY};
      bins         slverr = {AXI_SLVERR};
      bins         decerr = {AXI_DECERR};
      illegal_bins exokay = {AXI_EXOKAY};   // no exclusive access in AXI4-Lite
    }

    cp_strb: coverpoint t.strb iff (t.op == AXI_WRITE) {
      bins none        = {4'h0};
      bins full        = {4'hF};
      bins byte_lane[] = {4'h1, 4'h2, 4'h4, 4'h8};
      bins other       = {4'h3, 4'h5, 4'h6, 4'h7, 4'h9, 4'hA, 4'hB, 4'hC, 4'hD, 4'hE};
    }

    x_op_resp: cross cp_op, cp_resp {
      illegal_bins rd_slverr = binsof(cp_op) intersect {AXI_READ} &&
                               binsof(cp_resp) intersect {AXI_SLVERR};
    }

    x_op_addr_resp: cross cp_op, cp_addr, cp_resp {
      illegal_bins rd_mapped_err  = binsof(cp_op) intersect {AXI_READ} &&
                                    binsof(cp_addr) intersect {[0:5]} &&
                                    !binsof(cp_resp) intersect {AXI_OKAY};
      illegal_bins wr_id_not_slv  = binsof(cp_op) intersect {AXI_WRITE} &&
                                    binsof(cp_addr) intersect {0} &&
                                    !binsof(cp_resp) intersect {AXI_SLVERR};
      illegal_bins wr_rw_not_okay = binsof(cp_op) intersect {AXI_WRITE} &&
                                    binsof(cp_addr) intersect {[1:5]} &&
                                    !binsof(cp_resp) intersect {AXI_OKAY};
      illegal_bins unmapped_ok    = binsof(cp_addr) intersect {[6:63]} &&
                                    !binsof(cp_resp) intersect {AXI_DECERR};
    }

    x_strb_reg: cross cp_strb, cp_addr iff (t.op == AXI_WRITE && t.resp == AXI_OKAY) {
      ignore_bins not_writable = binsof(cp_addr) intersect {0, [6:63]};
    }
  endgroup

  // Hand-counted mirror of cg. A bin name is "<group>:<value>[.<value>...]".
  protected string       bin_names[$];        // every legal bin, in report order
  protected bit          is_bin[string];
  protected int unsigned hits[string];
  protected int unsigned illegal_hits[string];

  function new(string name, uvm_component parent);
    string ops[2];
    string addrs[9];
    string resps[3];
    string strbs[7];
    super.new(name, parent);
    cg = new();

    ops   = '{"READ", "WRITE"};
    addrs = '{"id", "ctrl", "scratch0", "scratch1", "scratch2", "scratch3",
              "unmapped_first", "unmapped_mid", "unmapped_last"};
    resps = '{"OKAY", "SLVERR", "DECERR"};
    strbs = '{"none", "full", "byte0", "byte1", "byte2", "byte3", "other"};

    foreach (ops[o])   add_bin({"op:", ops[o]});
    foreach (addrs[a]) add_bin({"addr:", addrs[a]});
    foreach (resps[r]) add_bin({"resp:", resps[r]});
    foreach (strbs[s]) add_bin({"strb:", strbs[s]});
    foreach (ops[o])
      foreach (resps[r])
        if (!(ops[o] == "READ" && resps[r] == "SLVERR"))
          add_bin({"op_x_resp:", ops[o], ".", resps[r]});
    foreach (ops[o])
      foreach (addrs[a])
        add_bin({"op_x_addr_x_resp:", ops[o], ".", addrs[a], ".", legal_resp(ops[o], addrs[a])});
    foreach (strbs[s])
      foreach (addrs[a])
        if (is_writable(addrs[a]))
          add_bin({"strb_x_reg:", strbs[s], ".", addrs[a]});
  endfunction

  virtual function void write(axi_lite_item t);
    string op   = (t.op == AXI_WRITE) ? "WRITE" : "READ";
    string addr = addr_bin(t.addr);
    string resp = t.resp.name().substr(4, t.resp.name().len() - 1);  // drop "AXI_"

    this.t = t;
    cg.sample();

    hit({"op:", op}, t);
    hit({"addr:", addr}, t);
    hit({"resp:", resp}, t);
    hit({"op_x_resp:", op, ".", resp}, t);
    hit({"op_x_addr_x_resp:", op, ".", addr, ".", resp}, t);
    if (t.op == AXI_WRITE) begin
      hit({"strb:", strb_bin(t.strb)}, t);
      if (t.resp == AXI_OKAY) hit({"strb_x_reg:", strb_bin(t.strb), ".", addr}, t);
    end
  endfunction

  protected function void add_bin(string name);
    bin_names.push_back(name);
    is_bin[name] = 1;
  endfunction

  // A sample that matches no legal bin is an illegal-bin hit.
  protected function void hit(string name, axi_lite_item t);
    if (is_bin.exists(name)) begin
      hits[name]++;
    end else begin
      illegal_hits[name]++;
      `uvm_error("COV_ILLEGAL", $sformatf("illegal bin %s hit by %s", name, t.convert2string()))
    end
  endfunction

  // The response the register map defines for an op/address bin.
  protected function string legal_resp(string op, string addr);
    if (is_unmapped(addr))             return "DECERR";
    if (op == "WRITE" && addr == "id") return "SLVERR";
    return "OKAY";
  endfunction

  protected function bit is_unmapped(string addr);
    return addr.len() >= 8 && addr.substr(0, 7) == "unmapped";
  endfunction

  protected function bit is_writable(string addr);
    return addr != "id" && !is_unmapped(addr);
  endfunction

  protected function string addr_bin(bit [31:0] addr);
    case (addr[7:2])
      0:       return "id";
      1:       return "ctrl";
      2,3,4,5: return $sformatf("scratch%0d", addr[7:2] - 2);
      6:       return "unmapped_first";
      63:      return "unmapped_last";
      default: return "unmapped_mid";
    endcase
  endfunction

  protected function string strb_bin(bit [3:0] strb);
    case (strb)
      4'h0:                   return "none";
      4'hF:                   return "full";
      4'h1, 4'h2, 4'h4, 4'h8: return $sformatf("byte%0d", $clog2(strb));
      default:                return "other";
    endcase
  endfunction

  protected function int unsigned count(string name);
    return hits.exists(name) ? hits[name] : 0;
  endfunction

  virtual function void report_phase(uvm_phase phase);
    int    covered = 0;
    string missing = "";
    string fname;

    foreach (bin_names[i]) begin
      if (count(bin_names[i]) > 0) covered++;
      else missing = {missing, " ", bin_names[i]};
    end
    `uvm_info("COV", $sformatf("functional coverage: %0d/%0d bins (%0.1f%%)", covered,
              bin_names.size(), 100.0 * covered / bin_names.size()), UVM_NONE)
    if (missing != "")
      `uvm_info("COV", {"uncovered bins:", missing}, UVM_MEDIUM)
`ifndef VERILATOR
    `uvm_info("COV", $sformatf("covergroup cg: %0.1f%%", cg.get_coverage()), UVM_NONE)
`endif

    if ($value$plusargs("COV_FILE=%s", fname)) begin
      int fd = $fopen(fname, "w");
      if (fd == 0) begin
        `uvm_error("COV", {"cannot open coverage file ", fname})
        return;
      end
      foreach (bin_names[i]) $fdisplay(fd, "bin %s %0d", bin_names[i], count(bin_names[i]));
      foreach (illegal_hits[n]) $fdisplay(fd, "illegal %s %0d", n, illegal_hits[n]);
      $fclose(fd);
    end
  endfunction

endclass
