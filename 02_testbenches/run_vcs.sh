#!/bin/bash
# run_vcs.sh - push-button VCS regression for all 7 Chip Yatra testbenches.
# Mirrors run_verilator.sh: compiles + runs each TB, tallies PASS/FAIL.
#
# Usage:
#   cd 02_testbenches
#   chmod +x run_vcs.sh && ./run_vcs.sh          # all 7 TBs, PASSED: 7/7
#   ./run_vcs.sh -w                              # also launch Verdi on any FAIL
#
# Requires: VCS on PATH (`vcs -full64 -platform` should resolve). Each TB is
# compiled from its filelist <name>.f (sitting next to the TB source in this
# folder), which already points at the matching RTL under ../01_rtl/ (and
# ../06_low_power/ for the low-power TB).

set -u
OPEN_VERDI_ON_FAIL=0
[[ "${1:-}" == "-w" ]] && OPEN_VERDI_ON_FAIL=1

TESTS=(
  tb_debouncer
  tb_edge_detector
  tb_bcd_counter
  tb_seg7_decoder
  tb_sleep_fsm
  tb_doorbell_top
  tb_doorbell_top_lowpower
)

WORKDIR=vcs_work
mkdir -p "$WORKDIR"
cd "$WORKDIR" || exit 1

PASS_COUNT=0
FAIL_LIST=()

for t in "${TESTS[@]}"; do
  echo "=================================================================="
  echo ">> $t"
  echo "=================================================================="

  vcs -full64 -sverilog -timescale=1ns/1ps \
      -debug_access+all -kdb -lca \
      -f "../${t}.f" \
      -l "${t}.vcs.log" \
      -o "simv_${t}"

  if [[ $? -ne 0 ]]; then
    echo "[COMPILE FAIL] $t  (see vcs_work/${t}.vcs.log)"
    FAIL_LIST+=("$t (compile)")
    continue
  fi

  ./"simv_${t}" -l "${t}.run.log"

  # Testbenches print PASS/FAIL themselves (same self-checking convention as
  # the Icarus/Verilator flow); grep the run log to keep the tally accurate
  # even if $finish exits 0 on a reported failure.
  if grep -qiE '(^|[^A-Z])FAIL' "${t}.run.log"; then
    echo "[FAIL] $t  (see vcs_work/${t}.run.log)"
    FAIL_LIST+=("$t (check)")
    [[ $OPEN_VERDI_ON_FAIL -eq 1 ]] && verdi -vcd "${t}.vcd" &
  elif grep -qiE 'PASS' "${t}.run.log"; then
    echo "[PASS] $t"
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    echo "[WARN] $t ran but printed no PASS/FAIL marker — check vcs_work/${t}.run.log"
    FAIL_LIST+=("$t (no marker)")
  fi
done

echo
echo "=================================================================="
echo "PASSED: ${PASS_COUNT}/${#TESTS[@]}"
if [[ ${#FAIL_LIST[@]} -gt 0 ]]; then
  echo "NEEDS ATTENTION:"
  printf '  - %s\n' "${FAIL_LIST[@]}"
fi
echo "Logs + waveforms: 02_testbenches/vcs_work/"
echo "=================================================================="
