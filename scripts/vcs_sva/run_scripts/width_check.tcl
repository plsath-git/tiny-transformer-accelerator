# FAIL.tcl - same sequence; FAIL/PASS is controlled by parameter override at build time

senv timePrecision

# FSDB setup
fsdbDumpfile ./waves/waves_width_check.fsdb
fsdbDumpvars 0 /          ;# dump everything (safe first)
fsdbDumpSVA  0
fsdbDumpon

# Initialize
force -deposit /pe_mac/rst_n 0
force -deposit /pe_mac/clk 0
run 1ns

# clock cycles in reset
force -deposit /pe_mac/clk 1
run 1ns
force -deposit /pe_mac/clk 0
run 1ns

force -deposit /pe_mac/clk 1
run 1ns
force -deposit /pe_mac/clk 0
run 1ns

# release reset
force -deposit /pe_mac/rst_n 1
run 1ns

# clock cycles after reset (assertion samples here)
force -deposit /pe_mac/clk 1
run 1ns
force -deposit /pe_mac/clk 0
run 1ns

force -deposit /pe_mac/clk 1
run 1ns
force -deposit /pe_mac/clk 0
run 1ns

fsdbDumpflush
quit

# FSDB dump is not showing cycles of clock and reset
# Need to ask Synopsys
