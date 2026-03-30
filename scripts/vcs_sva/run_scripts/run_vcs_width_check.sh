export VCS_HOME=/tools/vcs/2022.06
\rm -rf ./logs/*.log
\rm -rf ./waves/*.fsdb
mkdir -p ./logs
mkdir -p ./waves
vcs -full64 -sverilog -debug_access+all -kdb \
  -timescale=1ns/1ns \
  +define+ASSERT_ON \
  +incdir+${VCS_HOME}/packages/sva -y ${VCS_HOME}/packages/sva \
  -P ${VERDI_HOME}/share/PLI/VCS/LINUX64/novas.tab \
     ${VERDI_HOME}/share/PLI/VCS/LINUX64/pli.a \
  -l ./logs/compile_FAIL.log  -top pe_mac \
  -pvalue+/pe_mac/ACC_W=9 \
  ../../rtl/compute/pe_mac.v \
  -o simv_fail
./simv_fail -R -ucli -do ./run_scripts/width_check.tcl -l ./logs/FAIL_width_check.log +fsdb+sva_success
#vcs -full64 -sverilog -debug_access+all -kdb \
#  -timescale=1ns/1ns \
#  +define+ASSERT_ON \
#  +incdir+${VCS_HOME}/packages/sva -y ${VCS_HOME}/packages/sva \
#  -l ./logs/compile_PASS.log  -top pe_mac \
#  ../../rtl/compute/pe_mac.v \
#  -o simv_pass
#./simv_pass -R -ucli -do ./run_scripts/width_check.tcl -l ./logs/PASS_width_check.log
