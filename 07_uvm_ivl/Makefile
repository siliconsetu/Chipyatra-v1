SEED ?= 1
T ?= directed
IVL_UVM_HOME ?= $(HOME)/ivl_uvm
export IVL_UVM_HOME

TESTS = directed random wrap bounce debounce_edge glitch_storm long_hold keep_awake sleep_wake reset_count reset_sleep delivery impatient kids quiet_night morning_rush rainy_day stuck_button power_cut closure

COMP = iverilog -c cmds.f -DVW_IVLOG_GO2UVM -DIVL_UVM -g2012 -I$(IVL_UVM_HOME)/ivl_uvm_src -s tb_top -f flist.f
RUN = +SEED=$(SEED) +UVM_TESTNAME=db_

directed random: db.vvp
	vvp -l $@.log db.vvp $(RUN)$@_test

test: db.vvp
	vvp -l $(T).log db.vvp $(RUN)$(T)_test

lowpower: db_lp.vvp
	vvp -l lowpower.log db_lp.vvp $(RUN)$(T)_test

regress: db.vvp
	@$(MAKE) --no-print-directory summary VVP=db.vvp TAG=normal

regress_lp: db_lp.vvp
	@$(MAKE) --no-print-directory summary VVP=db_lp.vvp TAG=lowpower

summary:
	@for t in $(TESTS); do \
	  vvp -l $(TAG)_$$t.log $(VVP) $(RUN)$${t}_test +COV=$(TAG)_$$t.cov > /dev/null; \
	  if grep -q "DOORBELL: PASS" $(TAG)_$$t.log; then r=PASS; else r=FAIL; fi; \
	  printf '%-9s %-14s %s\n' $(TAG) $$t $$r; \
	done

db.vvp: FORCE
	$(COMP) -o $@ ../01_rtl/doorbell_top.v

db_lp.vvp: FORCE
	$(COMP) -DLOWPOWER -o $@ ../01_rtl/doorbell_top_lowpower.v

coverage: regress
	python3 cov_report.py normal_*.cov

coverage_lp: regress_lp
	python3 cov_report.py lowpower_*.cov

RTL_SUB = $(addprefix ../01_rtl/,debouncer.v edge_detector.v bcd_counter.v seg7_decoder.v blink_pulse.v sleep_fsm.v)
# condition (expression) coverage needs Verilator 5.034 or later
VEXPR := $(shell verilator --coverage-expr --version >/dev/null 2>&1 && echo --coverage-expr)
VLT = verilator --cc --exe --build --timing --coverage-line --coverage-toggle --coverage-user $(VEXPR) -Wno-fatal --top-module cc_replay -o sim

# Code coverage: record pins in each UVM test, replay on the RTL in Verilator
codecov: db.vvp
	@$(MAKE) --no-print-directory cc_run VVP=db.vvp TOP=../01_rtl/doorbell_top.v VDEF=

codecov_lp: db_lp.vvp
	@$(MAKE) --no-print-directory cc_run VVP=db_lp.vvp TOP=../01_rtl/doorbell_top_lowpower.v VDEF=-DLOWPOWER

cc_run:
	rm -rf cc && mkdir -p cc/decoder
	$(VLT) $(VDEF) -Mdir cc/obj cc_replay.sv $(TOP) $(RTL_SUB) $(CURDIR)/cc_main.cpp > cc/build.log 2>&1 || (tail -20 cc/build.log; false)
	@set -e; for t in $(TESTS); do \
	  mkdir -p cc/$$t; \
	  vvp $(VVP) $(RUN)$${t}_test +STIM=cc/$$t.stim > /dev/null; \
	  (cd cc/$$t && ../obj/sim +STIM=../$$t.stim > replay.log); \
	  grep -q "REPLAY cycles=[1-9][0-9]* mismatches=0$$" cc/$$t/replay.log || { echo "$$t: replay differs"; exit 1; }; \
	done
	@cd cc/decoder && ../obj/sim +DECODER > decoder.log && grep "DECODER inputs=16 errors=0$$" decoder.log
	python3 cc_report.py cc/*/coverage.dat

# SVA: same recorded pins, replayed in Verilator with assertions on
sva: db.vvp
	@$(MAKE) --no-print-directory sva_run VVP=db.vvp TOP=../01_rtl/doorbell_top.v VDEF=

sva_lp: db_lp.vvp
	@$(MAKE) --no-print-directory sva_run VVP=db_lp.vvp TOP=../01_rtl/doorbell_top_lowpower.v VDEF=-DLOWPOWER

sva_run:
	rm -rf sva && mkdir -p sva
	$(filter-out --coverage-expr,$(VLT)) --assert $(VDEF) -Mdir sva/obj cc_replay.sv db_sva.sv $(TOP) $(RTL_SUB) $(CURDIR)/cc_main.cpp > sva/build.log 2>&1 || (tail -20 sva/build.log; false)
	@set -e; for t in $(TESTS); do \
	  mkdir -p sva/$$t; \
	  vvp $(VVP) $(RUN)$${t}_test +STIM=sva/$$t.stim > /dev/null; \
	  (cd sva/$$t && ../obj/sim +STIM=../$$t.stim > replay.log); \
	  grep -q "REPLAY cycles=[1-9][0-9]* mismatches=0$$" sva/$$t/replay.log || { echo "$$t: replay differs"; exit 1; }; \
	done
	python3 sva_report.py sva/*/replay.log

clean:
	rm -rf cc sva code_coverage_report.txt sva_report.txt
	rm -f *.vvp *.log *.vcd *.cov coverage_report.txt

FORCE:
.PHONY: sva sva_lp sva_run codecov codecov_lp cc_run coverage coverage_lp directed random test lowpower regress regress_lp summary clean FORCE
