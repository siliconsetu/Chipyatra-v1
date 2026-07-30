#!/bin/bash
# run_vcs_lowpower.sh - push-button Session 6 flow.
# Compiles + runs tb_doorbell_top_lowpower with VCS, then opens the clock-
# gating waveform in Verdi with the low-power signal group pre-loaded.
#
# Usage:
#   cd 06_low_power
#   chmod +x run_vcs_lowpower.sh && ./run_vcs_lowpower.sh
#   ./run_vcs_lowpower.sh -nowave      # compile + run only, skip Verdi

set -u
SKIP_WAVE=0
[[ "${1:-}" == "-nowave" ]] && SKIP_WAVE=1

TB_DIR=../02_testbenches
WORKDIR=vcs_work
mkdir -p "$WORKDIR"
cd "$WORKDIR" || exit 1

vcs -full64 -sverilog -timescale=1ns/1ps \
    -debug_access+all -kdb -lca \
    -f "${TB_DIR}/tb_doorbell_top_lowpower.f" \
    -l tb_doorbell_top_lowpower.vcs.log \
    -o simv_lowpower

if [[ $? -ne 0 ]]; then
  echo "Compile failed — see 06_low_power/vcs_work/tb_doorbell_top_lowpower.vcs.log"
  exit 1
fi

./simv_lowpower -l tb_doorbell_top_lowpower.run.log
cat tb_doorbell_top_lowpower.run.log

if [[ $SKIP_WAVE -eq 0 ]]; then
  VCD="tb_doorbell_top_lowpower.vcd"
  if [[ -f "$VCD" ]]; then
    echo "Opening Verdi with the clock-gating signal group..."
    verdi -vcd "$VCD" -do "../../verdi/verdi_lowpower.do" &
  else
    echo "No $VCD found — check that tb_doorbell_top_lowpower.v calls \$dumpfile/\$dumpvars."
  fi
fi
