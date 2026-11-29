// axi_lite_pkg: AXI types, the register map the scoreboard models, and every
// testbench class in dependency order.
package axi_lite_pkg;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  typedef enum bit { AXI_READ, AXI_WRITE } axi_op_e;

  typedef enum bit [1:0] {
    AXI_OKAY   = 2'b00,
    AXI_EXOKAY = 2'b01,
    AXI_SLVERR = 2'b10,
    AXI_DECERR = 2'b11
  } axi_resp_e;

  // Register map of rtl/axi_lite_regs.sv
  localparam bit [31:0] ADDR_ID       = 32'h00;
  localparam bit [31:0] ADDR_CTRL     = 32'h04;
  localparam bit [31:0] ADDR_SCRATCH0 = 32'h08;
  localparam bit [31:0] ADDR_LAST     = 32'h14;   // SCRATCH3
  localparam int        NUM_REGS      = 6;
  localparam bit [31:0] ID_VALUE      = 32'hA11E_0001;

  `include "axi_lite_item.sv"
  `include "axi_lite_driver.sv"
  `include "axi_lite_monitor.sv"
  `include "axi_lite_agent.sv"
  `include "axi_lite_scoreboard.sv"
  `include "axi_lite_coverage.sv"
  `include "axi_lite_env.sv"
  `include "axi_lite_seq_lib.sv"
  `include "axi_lite_test_lib.sv"

endpackage
