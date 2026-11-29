# AXI4-Lite Register Block + UVM Testbench

An AXI4-Lite slave register block in SystemVerilog, verified with a complete
UVM (IEEE 1800.2) testbench that runs on the open-source Verilator simulator.
A fault-injection script checks that the testbench catches real bugs.

## Highlights

- **Spec-correct slave:** AW and W are accepted independently in either
  order, WSTRB is honored per byte, and responses are OKAY, SLVERR (write to
  the read-only ID register) or DECERR (unmapped address).
- **Full UVM environment:** a driver with randomized handshake delays, a
  passive monitor, a reference-model scoreboard, and functional coverage with
  illegal bins as invariants.
- **Protocol assertions:** five SVA properties check that VALID and its
  payload stay stable until READY, on every channel.
- **100% coverage:** 79/79 bins over 25 runs (5 tests × 5 seeds).
- **Fault injection:** `make mutate` injects 12 one-line RTL bugs. All 12
  are caught, and the report shows which check caught each.

## Quick start

Requirements: Verilator ≥ 5.052, a Verilator-compatible UVM library
(`UVM_HOME`, default `~/eda/uvm-verilator`), and Python 3. On macOS you also
need Homebrew `lz4`/`zlib` and a directory holding a stub `malloc.h`
(`MACOS_SHIM`, default `~/eda/macos-shim`).

```bash
make regress NSEEDS=5
```

```
  axi_lite_smoke_test      5/5 passed
  axi_lite_strobe_test     5/5 passed
  axi_lite_error_test      5/5 passed
  axi_lite_random_test     5/5 passed
  axi_lite_b2b_test        5/5 passed
runs: 25   failed: 0
Merged functional coverage over 25 runs: 79/79 bins (100.0%)
```

```bash
make mutate
```

```
baseline (no fault)     all 15 runs passed
M1_strb_ignored         KILLED    Data integrity: WSTRB ignored, writes update all bytes
...
12/12 mutants killed
```

`make help` lists every target.

## How to review

1. [`rtl/axi_lite_regs.sv`](rtl/axi_lite_regs.sv): the DUT, about 160 lines.
   Read the write path first, then the read path.
2. [`tb/axi_lite_scoreboard.sv`](tb/axi_lite_scoreboard.sv): what counts as
   correct behavior.
3. [`tb/axi_lite_if.sv`](tb/axi_lite_if.sv) (protocol assertions) and
   [`tb/axi_lite_driver.sv`](tb/axi_lite_driver.sv) (how AW/W ordering and
   handshake delays are randomized).
4. [`tb/axi_lite_coverage.sv`](tb/axi_lite_coverage.sv): what was exercised.
5. [`scripts/mutate.py`](scripts/mutate.py): the injected faults.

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

## Running individual tests

```bash
make run                                     # smoke test
make run TEST=axi_lite_random_test SEED=7    # any test, any seed
make run TEST=axi_lite_strobe_test VERBOSITY=UVM_MEDIUM   # print every transaction
make run WAVES=1                             # also write waves.fst
make regress NSEEDS=100                      # every test x seeds 1..100 + merged coverage
make cov                                     # re-print merged coverage of the last regression
make mutate                                  # fault injection: 12 RTL mutants must all be caught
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

## Fault injection

`make mutate` (`scripts/mutate.py`) checks that the testbench catches real bugs.
For an unmodified baseline and then each mutant, it copies the project to
`mutants/<name>/`, applies a one-line fault to the RTL, rebuilds, and runs every
test for seeds 1..`MUT_SEEDS` (default 3). The baseline must pass; every mutant
must make at least one run fail. The report is written to `mutants/report.txt`.

| Mutant | Fault class | Caught by | Tests that miss it |
|---|---|---|---|
| M1 | WSTRB ignored, writes update all bytes | scoreboard | smoke, error |
| M2 | Write to read-only ID returns OKAY | scoreboard, illegal coverage bin | smoke, strobe |
| M3 | SCRATCH3 decoded as unmapped | scoreboard, illegal coverage bin | error |
| M4 | BVALID dropped before BREADY | assertion `a_b_stable` | b2b |
| M5 | CTRL reads return SCRATCH0 | scoreboard | error |
| M6 | RVALID dropped before RREADY | assertion `a_r_stable` | — |
| M7 | CTRL resets to 0x1 instead of 0 | scoreboard | strobe, error |
| M8 | Write commits on AW alone, stale W data | scoreboard | error, b2b |
| M9 | W arriving before or with AW is accepted, then lost | timeout (write never completes) | — |
| M10 | BRESP changes while BVALID waits for BREADY | assertion `a_b_stable` | b2b |
| M11 | RDATA changes while RVALID waits for RREADY | assertion `a_r_stable` | — |
| M12 | ARREADY never asserted, reads deadlock | timeout | — |

Current result: 12/12 killed (`MUT_SEEDS=3`). The zero-delay traffic of
`axi_lite_b2b_test` misses the faults that only show while a channel waits
(M4, M8, M10). Random handshake delays are what expose these faults.

## Verilator notes

These are the places where the code works around Verilator 5.052 limitations:

- **Covergroups** compile but collect nothing. `axi_lite_coverage` keeps the
  covergroup for commercial simulators and also counts the same bins by hand.
- **`dist` on a ranged, aligned address** is mis-solved, so the item randomizes a
  word index and derives `addr` from it.
- **`dist` + inline `with {}` constraints** can conflict, so directed sequences call
  `item.disable_dist()` first.
- macOS has no `<malloc.h>`, which the UVM DPI code includes; `MACOS_SHIM`
  points at a directory with a stub one.
- "System has stack size 65520 kb which may be too small" is a harmless warning:
  macOS caps the stack at 64 MB.
