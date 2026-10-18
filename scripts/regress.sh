#!/usr/bin/env bash
# Run every test for seeds 1..NSEEDS in parallel, then merge coverage.
#
#   scripts/regress.sh <nseeds> <test> [<test> ...]
#
# Writes logs/<test>_<seed>.log and cov/<test>_<seed>.cov. Exits non-zero if
# any run fails or merged coverage is below 100%.
set -u

nseeds=$1; shift
tests=("$@")
jobs=$(sysctl -n hw.ncpu 2>/dev/null || nproc)

rm -rf logs cov
mkdir -p logs cov

run_one() {
  local t=$1 s=$2 log=logs/$1_$2.log
  ./obj_dir/sim +UVM_TESTNAME="$t" +UVM_VERBOSITY=UVM_LOW +UVM_NO_RELNOTES \
    +verilator+seed+"$s" +COV_FILE=cov/"$t"_"$s".cov > "$log" 2>&1
  if grep -q "TEST PASSED" "$log"; then echo "PASS $t $s"
  else echo "FAIL $t $s $log"; fi
}
export -f run_one

for t in "${tests[@]}"; do
  for s in $(seq 1 "$nseeds"); do echo "$t $s"; done
done | xargs -P "$jobs" -n 2 bash -c 'run_one "$@"' _ > logs/results.txt

total=$(wc -l < logs/results.txt | tr -d ' ')
fails=$(grep -c '^FAIL' logs/results.txt)
for t in "${tests[@]}"; do
  printf "  %-22s %3d/%d passed\n" "$t" \
    "$(grep -c "^PASS $t " logs/results.txt)" "$nseeds"
done
echo "runs: $total   failed: $fails"
grep '^FAIL' logs/results.txt | head -20

python3 scripts/cov_merge.py cov/*.cov
cov_status=$?

[ "$fails" -eq 0 ] && [ "$cov_status" -eq 0 ]
