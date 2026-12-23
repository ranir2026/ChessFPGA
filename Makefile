SHELL := bash

MODULES := knight king rook bishop

# shared RTL that some modules instantiate
COMMON_RTL := rtl/ray_fill.v

IVERILOG := iverilog
VVP      := vvp
IFLAGS   := -g2012

.PHONY: test clean $(MODULES)

# default target: run every module's test
test: $(MODULES)
	@echo ""
	@echo "ALL TESTS PASSED"

# one rule that handles every module name in MODULES
$(MODULES):
	@echo "--- $@ ---"
	@$(IVERILOG) $(IFLAGS) -o sim_$@ rtl/$@_attacks.v $(COMMON_RTL) tb/tb_$@.v
	@$(VVP) sim_$@ | tee out_$@.log
	@grep -q "PASS" out_$@.log && ! grep -q "FAIL" out_$@.log || { echo "[$@] FAILED"; exit 1; }
	@echo "[$@] OK"

clean:
	rm -f sim_* out_*.log *.vcd