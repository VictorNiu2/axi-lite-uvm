// AXI4-Lite slave register block (32-bit data).
//
// Register map (byte addresses, ADDR_W low bits decoded, addr[1:0] ignored):
//   0x00  ID        RO   ID_VALUE      write -> SLVERR, no effect
//   0x04  CTRL      RW   0x0000_0000   drives ctrl_o
//   0x08  SCRATCH0  RW   0x0000_0000
//   0x0C  SCRATCH1  RW   0x0000_0000
//   0x10  SCRATCH2  RW   0x0000_0000
//   0x14  SCRATCH3  RW   0x0000_0000
//   other           --   read/write -> DECERR, read data 0
//
// AW and W are accepted independently (either may arrive first). One write and
// one read may be outstanding at a time. WSTRB is honored per byte.
module axi_lite_regs #(
  parameter int          ADDR_W   = 8,
  parameter logic [31:0] ID_VALUE = 32'hA11E_0001
) (
  input  logic              aclk,
  input  logic              aresetn,

  // Write address channel
  input  logic [ADDR_W-1:0] s_awaddr,
  input  logic [2:0]        s_awprot,
  input  logic              s_awvalid,
  output logic              s_awready,

  // Write data channel
  input  logic [31:0]       s_wdata,
  input  logic [3:0]        s_wstrb,
  input  logic              s_wvalid,
  output logic              s_wready,

  // Write response channel
  output logic [1:0]        s_bresp,
  output logic              s_bvalid,
  input  logic              s_bready,

  // Read address channel
  input  logic [ADDR_W-1:0] s_araddr,
  input  logic [2:0]        s_arprot,
  input  logic              s_arvalid,
  output logic              s_arready,

  // Read data channel
  output logic [31:0]       s_rdata,
  output logic [1:0]        s_rresp,
  output logic              s_rvalid,
  input  logic              s_rready,

  output logic [31:0]       ctrl_o
);

  localparam logic [1:0] RESP_OKAY   = 2'b00;
  localparam logic [1:0] RESP_SLVERR = 2'b10;
  localparam logic [1:0] RESP_DECERR = 2'b11;

  typedef logic [ADDR_W-3:0] idx_t;  // word index = addr[ADDR_W-1:2]
  localparam idx_t IDX_ID       = idx_t'(0);
  localparam idx_t IDX_CTRL     = idx_t'(1);
  localparam idx_t IDX_SCRATCH0 = idx_t'(2);
  localparam idx_t NUM_REGS     = idx_t'(6);

  logic [31:0] ctrl_q;
  logic [31:0] scratch_q [4];

  // Captured write address/data, held until the write commits.
  logic              aw_full, w_full;
  logic [ADDR_W-1:0] awaddr_q;
  logic [31:0]       wdata_q;
  logic [3:0]        wstrb_q;

  assign s_awready = !aw_full;
  assign s_wready  = !w_full;
  assign s_arready = !s_rvalid;
  assign ctrl_o    = ctrl_q;

  // A write commits once both halves are captured and the previous B is gone.
  wire write_commit = aw_full && w_full && !s_bvalid;

  wire idx_t w_idx = awaddr_q[ADDR_W-1:2];
  wire idx_t r_idx = s_araddr[ADDR_W-1:2];
  // Slot within scratch_q[]; only meaningful when the index is a SCRATCH register.
  wire [1:0] w_slot = 2'(w_idx - IDX_SCRATCH0);
  wire [1:0] r_slot = 2'(r_idx - IDX_SCRATCH0);

  function automatic logic [31:0] apply_strb(logic [31:0] old_val, logic [31:0] new_val,
                                             logic [3:0] strb);
    logic [31:0] result = old_val;
    for (int i = 0; i < 4; i++)
      if (strb[i]) result[8*i +: 8] = new_val[8*i +: 8];
    return result;
  endfunction

  // Write path
  always_ff @(posedge aclk or negedge aresetn) begin
    if (!aresetn) begin
      aw_full   <= 1'b0;
      w_full    <= 1'b0;
      awaddr_q  <= '0;
      wdata_q   <= '0;
      wstrb_q   <= '0;
      s_bvalid  <= 1'b0;
      s_bresp   <= RESP_OKAY;
      ctrl_q    <= '0;
      for (int i = 0; i < 4; i++) scratch_q[i] <= '0;
    end else begin
      if (s_awvalid && s_awready) begin
        awaddr_q <= s_awaddr;
        aw_full  <= 1'b1;
      end
      if (s_wvalid && s_wready) begin
        wdata_q <= s_wdata;
        wstrb_q <= s_wstrb;
        w_full  <= 1'b1;
      end

      if (write_commit) begin
        aw_full  <= 1'b0;
        w_full   <= 1'b0;
        s_bvalid <= 1'b1;
        if (w_idx == IDX_ID) begin
          s_bresp <= RESP_SLVERR;
        end else if (w_idx == IDX_CTRL) begin
          ctrl_q  <= apply_strb(ctrl_q, wdata_q, wstrb_q);
          s_bresp <= RESP_OKAY;
        end else if (w_idx < NUM_REGS) begin
          scratch_q[w_slot] <= apply_strb(scratch_q[w_slot], wdata_q, wstrb_q);
          s_bresp <= RESP_OKAY;
        end else begin
          s_bresp <= RESP_DECERR;
        end
      end else if (s_bvalid && s_bready) begin
        s_bvalid <= 1'b0;
      end
    end
  end

  // Read path
  always_ff @(posedge aclk or negedge aresetn) begin
    if (!aresetn) begin
      s_rvalid <= 1'b0;
      s_rdata  <= '0;
      s_rresp  <= RESP_OKAY;
    end else if (s_arvalid && s_arready) begin
      s_rvalid <= 1'b1;
      s_rresp  <= RESP_OKAY;
      if (r_idx == IDX_ID)              s_rdata <= ID_VALUE;
      else if (r_idx == IDX_CTRL)       s_rdata <= ctrl_q;
      else if (r_idx < NUM_REGS)        s_rdata <= scratch_q[r_slot];
      else begin
        s_rdata <= '0;
        s_rresp <= RESP_DECERR;
      end
    end else if (s_rvalid && s_rready) begin
      s_rvalid <= 1'b0;
    end
  end

  // PROT and the byte-offset address bits are accepted but unused.
  wire unused_ok = ^{s_awprot, s_arprot, s_araddr[1:0], awaddr_q[1:0]};

endmodule
