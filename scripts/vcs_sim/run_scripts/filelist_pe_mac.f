+incdir+../../tb
+incdir+../../tb/tests

../../rtl/compute/pe_mac.v

# Package FIRST
../../tb/pe_mac_pkg.sv

# Interface next (often depends on package params)
../../tb/pe_mac_if.sv

# New TB package that includes driver/monitor/scoreboard
../../tb/pe_mac_tb_pkg.sv

../../tb/pe_mac_assertions.sv

# Tests package (includes test bodies)
../../tb/tests/pe_mac_tests_pkg.sv

# TB top last
../../tb/pe_mac_tb_top.sv
