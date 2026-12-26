SEED ?= 1
IVL_UVM_HOME ?= $(HOME)/ivl_uvm
export IVL_UVM_HOME

COMP = iverilog -c cmds.f -DVW_IVLOG_GO2UVM -DIVL_UVM -g2012 -I$(IVL_UVM_HOME)/ivl_uvm_src -s tb_top -f flist.f

directed:
	$(COMP) -o db.vvp ../01_rtl/doorbell_top.v
	vvp -l directed.log db.vvp +UVM_TESTNAME=db_directed_test

random:
	$(COMP) -o db.vvp ../01_rtl/doorbell_top.v
	vvp -l random.log db.vvp +UVM_TESTNAME=db_random_test +SEED=$(SEED)

lowpower:
	$(COMP) -DLOWPOWER -o db_lp.vvp ../01_rtl/doorbell_top_lowpower.v
	vvp -l lowpower.log db_lp.vvp +UVM_TESTNAME=db_directed_test

clean:
	rm -f *.vvp *.log *.vcd

.PHONY: directed random lowpower clean
