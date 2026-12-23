SHELL := bash

MODULES := knight king rook bishop queen pawn move_serializer castle_gen move_gen legal_filter game_state perft

# all RTL, so modules can instantiate each other (e.g. queen uses rook and bishop)
RTL := $(wildcard rtl/*.v)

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
	@$(IVERILOG) $(IFLAGS) -o sim_$@ $(RTL) tb/tb_$@.v
	@$(VVP) sim_$@ | tee out_$@.log
	@grep -q "PASS" out_$@.log && ! grep -q "FAIL" out_$@.log || { echo "[$@] FAILED"; exit 1; }
	@echo "[$@] OK"

clean:
	rm -f sim_* out_*.log *.vcd