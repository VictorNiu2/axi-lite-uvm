#!/usr/bin/env python3
"""Fault injection (mutation testing) for the AXI4-Lite testbench.

    scripts/mutate.py [--seeds N] [--only NAME ...]

Each mutant is a one-line change to rtl/axi_lite_regs.sv. For an unmodified
baseline and then every mutant, the project is copied to mutants/<name>/,
rebuilt, and every test is run for seeds 1..N. A mutant is KILLED if any run
fails, and the report names the checkers that fired. Exits 1 if the baseline
fails or any mutant survives.
"""
import argparse
import concurrent.futures
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RTL = "rtl/axi_lite_regs.sv"
TESTS = ["axi_lite_smoke_test", "axi_lite_strobe_test", "axi_lite_error_test",
         "axi_lite_random_test", "axi_lite_b2b_test"]

# (name, fault class, original text, mutated text)
MUTANTS = [
    ("M1_strb_ignored", "Data integrity: WSTRB ignored, writes update all bytes",
     "if (strb[i]) result", "if (1'b1) result"),
    ("M2_id_writable", "Access permission: write to read-only ID returns OKAY",
     "s_bresp <= RESP_SLVERR;", "s_bresp <= RESP_OKAY;"),
    ("M3_decode_off_by_one", "Address decode: SCRATCH3 decoded as unmapped",
     "NUM_REGS     = idx_t'(6)", "NUM_REGS     = idx_t'(5)"),
    ("M4_bvalid_drop", "Protocol: BVALID dropped before BREADY",
     "end else if (s_bvalid && s_bready) begin", "end else if (s_bvalid) begin"),
    ("M5_read_mux", "Read mux: CTRL reads return SCRATCH0",
     "s_rdata <= ctrl_q;", "s_rdata <= scratch_q[0];"),
    ("M6_rvalid_drop", "Protocol: RVALID dropped before RREADY",
     "end else if (s_rvalid && s_rready) begin", "end else if (s_rvalid) begin"),
    ("M7_ctrl_reset", "Reset: CTRL resets to 0x1 instead of 0",
     "ctrl_q    <= '0;", "ctrl_q    <= 32'h0000_0001;"),
    ("M8_commit_without_w", "Channel ordering: write commits on AW alone, stale W data",
     "wire write_commit = aw_full && w_full && !s_bvalid;",
     "wire write_commit = aw_full && !s_bvalid;"),
    ("M9_wfirst_dropped", "Channel ordering: W arriving before/with AW is accepted, then lost",
     "if (s_wvalid && s_wready) begin",
     "if (s_wvalid && s_wready && aw_full) begin"),
    ("M10_bresp_unstable", "Payload stability: BRESP changes while BVALID waits for BREADY",
     "end else if (s_bvalid && s_bready) begin",
     "end else if (s_bvalid && !s_bready) begin s_bresp <= s_bresp ^ 2'b01; "
     "end else if (s_bvalid && s_bready) begin"),
    ("M11_rdata_unstable", "Payload stability: RDATA changes while RVALID waits for RREADY",
     "end else if (s_rvalid && s_rready) begin",
     "end else if (s_rvalid && !s_rready) begin s_rdata <= ~s_rdata; "
     "end else if (s_rvalid && s_rready) begin"),
    ("M12_arready_stuck", "Liveness: ARREADY never asserted, reads deadlock",
     "assign s_arready = !s_rvalid;",
     "assign s_arready = 1'b0;"),
]

UVM_MSG = re.compile(r"^UVM_(?:ERROR|FATAL) .* @ .*?\[(\w+)\]")
ASSERTION = re.compile(r"Assertion failed in [\w.]*?\b(a_\w+)")
CHECKER_NAMES = {"SCB": "scoreboard", "MON": "monitor", "COV_ILLEGAL": "illegal coverage bin",
                 "PH_TIMEOUT": "timeout"}


def checkers_fired(log_path):
    """Names of the checkers that reported errors in one simulation log."""
    fired = set()
    with open(log_path, errors="replace") as f:
        for line in f:
            m = ASSERTION.search(line)
            if m:
                fired.add(f"assertion {m.group(1)}")
                continue
            m = UVM_MSG.match(line)
            if m:
                fired.add(CHECKER_NAMES.get(m.group(1), m.group(1)))
    return fired


def run_sim(work, test, seed):
    log = os.path.join(work, "logs", f"{test}_{seed}.log")
    with open(log, "w") as f:
        try:
            subprocess.run(["./obj_dir/sim", f"+UVM_TESTNAME={test}", "+UVM_VERBOSITY=UVM_LOW",
                            "+UVM_NO_RELNOTES", f"+verilator+seed+{seed}"],
                           cwd=work, stdout=f, stderr=subprocess.STDOUT, timeout=300)
        except subprocess.TimeoutExpired:
            f.write("\nHOST TIMEOUT\n")
    with open(log, errors="replace") as f:
        passed = "TEST PASSED" in f.read()
    return test, seed, passed, log


def evaluate(name, old, new, seeds):
    """Build one (possibly mutated) copy and run every test. Returns a result dict."""
    work = os.path.join(ROOT, "mutants", name)
    if os.path.isdir(work):
        shutil.rmtree(work)
    os.makedirs(os.path.join(work, "logs"))
    for d in ("rtl", "tb", "scripts"):
        shutil.copytree(os.path.join(ROOT, d), os.path.join(work, d))
    shutil.copy(os.path.join(ROOT, "Makefile"), work)

    if old is not None:
        path = os.path.join(work, RTL)
        src = open(path).read()
        if src.count(old) != 1:
            return {"name": name, "error": f"pattern found {src.count(old)} times, expected 1"}
        open(path, "w").write(src.replace(old, new))

    with open(os.path.join(work, "build.log"), "w") as f:
        if subprocess.run(["make", "build"], cwd=work, stdout=f, stderr=subprocess.STDOUT).returncode:
            return {"name": name, "error": "build failed (see build.log)"}

    jobs = [(t, s) for t in TESTS for s in range(1, seeds + 1)]
    with concurrent.futures.ThreadPoolExecutor(os.cpu_count()) as pool:
        runs = list(pool.map(lambda j: run_sim(work, *j), jobs))
    shutil.rmtree(os.path.join(work, "obj_dir"))   # ~100s of MB per mutant

    failed_tests = {t for t, _, passed, _ in runs if not passed}
    fired = set()
    for _, _, passed, log in runs:
        if not passed:
            fired |= checkers_fired(log)
    return {"name": name, "failed_tests": failed_tests, "fired": fired,
            "failed_runs": sum(1 for r in runs if not r[2]), "total_runs": len(runs)}


def fmt_tests(failed_tests):
    return "  ".join(f"{t.replace('axi_lite_', '').replace('_test', '')}:"
                     f"{'FAIL' if t in failed_tests else 'pass'}" for t in TESTS)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--seeds", type=int, default=3, help="seeds per test (default 3)")
    ap.add_argument("--only", nargs="*", help="run only these mutants (e.g. M6_rvalid_drop)")
    args = ap.parse_args()

    selected = [m for m in MUTANTS if not args.only or m[0] in args.only]
    lines = []

    def emit(s=""):
        print(s, flush=True)
        lines.append(s)

    emit(f"Fault injection: {len(selected)} mutants x {len(TESTS)} tests x {args.seeds} seeds")
    emit()

    base = evaluate("baseline", None, None, args.seeds)
    if "error" in base or base["failed_tests"]:
        emit(f"baseline  BROKEN: {base.get('error') or fmt_tests(base['failed_tests'])}")
        emit("The unmodified design must pass before mutants mean anything.")
        sys.exit(1)
    emit(f"baseline (no fault)     all {base['total_runs']} runs passed")
    emit()

    survivors = 0
    for name, fault, old, new in selected:
        r = evaluate(name, old, new, args.seeds)
        if "error" in r:
            emit(f"{name:<22}  ERROR: {r['error']}")
            survivors += 1
            continue
        killed = bool(r["failed_tests"])
        survivors += not killed
        emit(f"{name:<22}  {'KILLED  ' if killed else 'SURVIVED'}  {fault}")
        emit(f"{'':<24}{fmt_tests(r['failed_tests'])}")
        if killed:
            emit(f"{'':<24}caught by: {', '.join(sorted(r['fired'])) or 'no error message (run failed)'}"
                 f"   ({r['failed_runs']}/{r['total_runs']} runs failed)")

    emit()
    emit(f"{len(selected) - survivors}/{len(selected)} mutants killed")
    with open(os.path.join(ROOT, "mutants", "report.txt"), "w") as f:
        f.write("\n".join(lines) + "\n")
    sys.exit(1 if survivors else 0)


if __name__ == "__main__":
    main()
