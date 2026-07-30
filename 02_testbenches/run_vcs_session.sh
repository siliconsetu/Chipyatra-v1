#!/bin/bash
# run_vcs_session.sh - compile + run ONE testbench with VCS, then optionally
# open its waveform in Verdi. Handy when walking through a single module live
# in Session 4/5 instead of the full 7-TB regression.
#
# Usage:
#   cd 02_testbenches
#   chmod +x run_vcs_session.sh
#   ./run_vcs_session.sh bcd_counter          # compile + run only
#   ./run_vcs_session.sh bcd_counter -w        # compile + run + open Verdi
#   ./run_vcs_session.sh doorbell_top_lowpower -w
#
# <name> must match one of the filelists/tb_<name>.f files.

set -u
NAME="${1:-}"
OPEN_VERDI=0
[[ "${2:-}" == "-w" ]] && OPEN_VERDI=1

if [[ -z "$NAME" ]]; then
  echo "Usage: $0 <module_name> [-w]"
  echo "  e.g. $0 bcd_counter"
  echo "       $0 doorbell_top_lowpower -w"
  exit 1
fi

FLIST="tb_${NAME}.f"
if [[ ! -f "$FLIST" ]]; then
  echo "No filelist found at $FLIST"
  echo "Available:"
  ls tb_*.f | sed 's#tb_##; s#\.f##; s/^/  - /'
  exit 1
fi

WORKDIR=vcs_work
mkdir -p "$WORKDIR"
cd "$WORKDIR" || exit 1

vcs -full64 -sverilog -timescale=1ns/1ps \
    -debug_access+all -kdb -lca \
    -f "../${FLIST}" \
    -l "tb_${NAME}.vcs.log" \
    -o "simv_tb_${NAME}" || { echo "Compile failed — see vcs_work/tb_${NAME}.vcs.log"; exit 1; }

./"simv_tb_${NAME}" -l "tb_${NAME}.run.log"
cat "tb_${NAME}.run.log"

if [[ $OPEN_VERDI -eq 1 ]]; then
  VCD="tb_${NAME}.vcd"
  if [[ -f "$VCD" ]]; then
    verdi -vcd "$VCD" -do "../../verdi/verdi_wave.do" &
  else
    echo "No $VCD found — check that the testbench calls \$dumpfile/\$dumpvars."
  fi
fi
