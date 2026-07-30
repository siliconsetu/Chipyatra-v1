# verdi_wave.do - generic Chip Yatra waveform bring-up for Verdi.
#
# Usage (VCD produced by any of the testbenches — same $dumpfile/$dumpvars
# used for the Icarus/Verilator flow works here unchanged):
#   verdi -vcd <dump>.vcd -do verdi/verdi_wave.do
#
# Also auto-launched by run_vcs_session.sh <module> -w
#
# What it does: opens a nWave window, pulls in every signal from the
# dumped scope, and zooms to fit. Adjust the -pattern below (or add explicit
# wvAddSignal calls) once you know the instance hierarchy you care about —
# e.g. "*doorbell_top*" to scope to just the top-level integration.

verdiSetActWin -win $_nWave
wvCreateWindow

set sigList [wvGetSignalListByPattern -win $_nWave -pattern "*" -recursive 1]
if {[llength $sigList] > 0} {
    wvAddSignal -win $_nWave $sigList
}

wvZoomAll -win $_nWave
