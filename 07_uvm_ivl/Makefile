SEED ?= 1
T ?= directed
IVL_UVM_HOME ?= $(HOME)/ivl_uvm
export IVL_UVM_HOME

TESTS = directed random wrap bounce debounce_edge glitch_storm long_hold keep_awake sleep_wake reset_count reset_sleep delivery impatient kids quiet_night morning_rush rainy_day stuck_button power_cut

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
	  vvp -l $(TAG)_$$t.log $(VVP) $(RUN)$${t}_test > /dev/null; \
	  if grep -q "DOORBELL: PASS" $(TAG)_$$t.log; then r=PASS; else r=FAIL; fi; \
	  printf '%-9s %-14s %s\n' $(TAG) $$t $$r; \
	done

db.vvp: FORCE
	$(COMP) -o $@ ../01_rtl/doorbell_top.v

db_lp.vvp: FORCE
	$(COMP) -DLOWPOWER -o $@ ../01_rtl/doorbell_top_lowpower.v

clean:
	rm -f *.vvp *.log *.vcd

FORCE:
.PHONY: directed random test lowpower regress regress_lp summary clean FORCE
