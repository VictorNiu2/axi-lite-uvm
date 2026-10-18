# AXI4-Lite register block + UVM testbench

An AXI4-Lite slave register block and a UVM (IEEE 1800.2-2020) testbench, set up
to run with Verilator on macOS.

## Register map (`rtl/axi_lite_regs.sv`)

| Addr | Name     | Access | Reset         | Notes                         |
|------|----------|--------|---------------|-------------------------------|
| 0x00 | ID       | RO     | `0xA11E_0001` | write returns SLVERR          |
| 0x04 | CTRL     | RW     | 0             | drives `ctrl_o`               |
| 0x08 | SCRATCH0 | RW     | 0             |                               |
| 0x0C | SCRATCH1 | RW     | 0             |                               |
| 0x10 | SCRATCH2 | RW     | 0             |                               |
| 0x14 | SCRATCH3 | RW     | 0             |                               |
| else | —        | —      | —             | read/write return DECERR      |

WSTRB is honored per byte. AW and W may arrive in either order.

## Testbench

```
tb_top.sv                clock/reset, DUT, interface, run_test()
axi_lite_if.sv           signals, driver/monitor clocking blocks, protocol assertions
axi_lite_pkg.sv          types, register map constants, includes the classes below
  axi_lite_item          transaction + handshake delay knobs
  axi_lite_driver        AXI master: AW/W driven concurrently with random delays
  axi_lite_monitor       rebuilds transactions from handshakes -> analysis port
  axi_lite_agent         driver + sequencer + monitor
  axi_lite_scoreboard    reference model of the register map; checks resp + rdata
  axi_lite_coverage      op x register, response, strobe coverage
  axi_lite_env           agent + scoreboard + coverage
  axi_lite_seq_lib       reset / rw / strobe / error / random sequences
  axi_lite_test_lib      tests (below)
```

| Test                   | What it does                                              |
|------------------------|-----------------------------------------------------------|
| `axi_lite_smoke_test`  | reset values, then write/read-back of every RW register   |
| `axi_lite_strobe_test` | single-byte, empty and split strobes, with read-back      |
| `axi_lite_error_test`  | write to RO ID (SLVERR), unmapped reads/writes (DECERR)   |
| `axi_lite_random_test` | random traffic and delays; `+NUM_ITEMS=<n>` (default 500) |
| `axi_lite_b2b_test`    | random traffic with all handshakes back-to-back           |

## Running

```bash
make run                                     # smoke test
make run TEST=axi_lite_random_test SEED=7    # any test, any seed
make run TEST=axi_lite_strobe_test VERBOSITY=UVM_MEDIUM   # print every transaction
make run WAVES=1                             # also write waves.fst
make regress NSEEDS=100                      # every test x seeds 1..100 + merged coverage
make cov                                     # re-print merged coverage of the last regression
make lint                                    # strict Verilator lint of the RTL
```

One build serves every test, so switching tests or seeds doesn't recompile. A
rebuild after editing any source takes about a minute. Open `waves.fst` with
Surfer (VS Code extension or standalone) or GTKWave.

## Functional coverage

`axi_lite_coverage` defines 79 bins:

| Group              | Bins | Contents                                                          |
|--------------------|-----:|-------------------------------------------------------------------|
| `op`               | 2    | READ, WRITE                                                       |
| `addr`             | 9    | each register; unmapped first (0x18), middle, last (0xFC)         |
| `resp`             | 3    | OKAY, SLVERR, DECERR (EXOKAY illegal)                             |
| `strb`             | 7    | none, full, each single byte lane, other (writes)                 |
| `op_x_resp`        | 5    | legal op/response pairs (READ x SLVERR illegal)                   |
| `op_x_addr_x_resp` | 18   | the response the map defines per op/address; any other is illegal |
| `strb_x_reg`       | 35   | every strobe bin x every writable register                        |

An illegal-bin hit raises `UVM_ERROR [COV_ILLEGAL]`. Each regression run dumps its
counts to `cov/<test>_<seed>.cov`, and `scripts/cov_merge.py` merges them into
`cov/coverage_report.txt` (per-group minimum hits, per-test contribution,
uncovered bins). `make regress` fails unless merged coverage is 100% with no
illegal hits.

## Verilator notes

These are the places where the code works around Verilator 5.052 limitations:

- **Covergroups** compile but collect nothing. `axi_lite_coverage` keeps the
  covergroup for commercial simulators and also counts the same bins by hand.
- **`dist` on a ranged, aligned address** is mis-solved, so the item randomizes a
  word index and derives `addr` from it.
- **`dist` + inline `with {}` constraints** can conflict, so directed sequences call
  `item.disable_dist()` first.
- Requires `~/eda/uvm-verilator` (UVM library) and `~/eda/macos-shim/malloc.h`
  (macOS has no `<malloc.h>`). Override with `UVM_HOME=` / `MACOS_SHIM=`.
- "System has stack size 65520 kb which may be too small" is a harmless warning:
  macOS caps the stack at 64 MB.
