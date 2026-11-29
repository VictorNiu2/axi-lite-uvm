# AXI4-Lite register block + UVM testbench, simulated with Verilator on macOS.
#
#   make run TEST=axi_lite_random_test SEED=7 WAVES=1
#   make regress NSEEDS=100 every test x seeds 1..NSEEDS in parallel, then
#                           merge coverage (fails on any test failure or hole)
#   make cov                re-merge coverage from the last regression
#   make mutate             fault injection: every test must catch every RTL mutant
#   make lint               strict lint of the RTL only

UVM_HOME   ?= $(HOME)/eda/uvm-verilator
MACOS_SHIM ?= $(HOME)/eda/macos-shim
BREW       := $(shell brew --prefix 2>/dev/null)

TEST       ?= axi_lite_smoke_test
SEED       ?= 1
VERBOSITY  ?= UVM_LOW
WAVES      ?= 0

TESTS      = axi_lite_smoke_test axi_lite_strobe_test axi_lite_error_test \
             axi_lite_random_test axi_lite_b2b_test
NSEEDS     ?= 3
MUT_SEEDS  ?= 3

RTL        = rtl/axi_lite_regs.sv
TB         = tb/axi_lite_if.sv tb/axi_lite_pkg.sv tb/tb_top.sv
TB_DEPS    = $(wildcard tb/*.sv)

VFLAGS = --binary --timing --vpi --assert -j 0 \
         --trace-fst --trace-structs \
         --timescale 1ns/1ps \
         -Wno-fatal -Wno-lint -Wno-style \
         -CFLAGS "-Wno-unknown-warning-option -I$(MACOS_SHIM) -I$(BREW)/include" \
         -LDFLAGS "-L$(BREW)/lib -llz4 -lz" \
         +incdir+$(UVM_HOME)/src +incdir+tb \
         --top-module tb_top -o sim

UVM_SRCS = $(UVM_HOME)/src/uvm_pkg.sv $(UVM_HOME)/src/dpi/uvm_dpi.cc

RUNFLAGS = +UVM_TESTNAME=$(TEST) +UVM_VERBOSITY=$(VERBOSITY) +UVM_NO_RELNOTES \
           +verilator+seed+$(SEED)
ifeq ($(WAVES),1)
RUNFLAGS += +WAVES
endif

.PHONY: all help build run regress cov mutate lint clean
all: run

help:
	@echo "  make run [TEST=..] [SEED=n] [WAVES=1]  one test (default axi_lite_smoke_test)"
	@echo "  make regress [NSEEDS=n]               every test x seeds 1..n + merged coverage"
	@echo "  make cov                              re-print coverage of the last regression"
	@echo "  make mutate [MUT_SEEDS=n]             fault injection: every RTL mutant must be caught"
	@echo "  make lint                             verilator -Wall on the RTL"
	@echo "  make clean                            remove obj_dir, logs, cov, mutants, waves"
	@echo "Tests: $(TESTS)"

build: obj_dir/sim
obj_dir/sim: $(RTL) $(TB_DEPS)
	verilator $(VFLAGS) $(UVM_SRCS) $(RTL) $(TB)

run: obj_dir/sim
	./obj_dir/sim $(RUNFLAGS)

regress: obj_dir/sim
	scripts/regress.sh $(NSEEDS) $(TESTS)

cov:
	python3 scripts/cov_merge.py cov/*.cov

mutate:
	python3 scripts/mutate.py --seeds $(MUT_SEEDS)

lint:
	verilator --lint-only -Wall $(RTL)

clean:
	rm -rf obj_dir logs cov mutants waves.fst build.log
