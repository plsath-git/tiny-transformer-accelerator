# vc_static_shell -full64 -out_dir RESULTS_PE_MAC -f ./run_scripts/vcst_lint_pe_mac.tcl

# Reading DB files
#set search_path /lab/libraries/avago/digital/cln05ff/tsmc5ff_sc06t0750v.Rev_v1.2.12/db
#set link_library tsmc5ff_sc06t0750v_pssg_s300_v0670_t-40_xcwccwt.db

# Enabling platform for running VC SpyGlass Lint
set_app_var enable_lint true

# Enabling Implementation aware flow
set_app_var lint_impl_mode true

# Configuring the tags and parameters
# configure_lint_tag -enable -tag "DetectOptimizedConstRegister" -goal test_goal
# configure_lint_setup -goal test_goal

configure_console_messages -show both -tags [get_tags -app DESIGN]

# Reading Design
analyze -format sverilog \
	{../../rtl/compute/pe_mac.v \
	 } -vcs { +define+DC }

elaborate pe_mac -vcs { -liblist_work -liblist_nocelldiff }

report_link

# Invoke Lint
check_lint

# Reporting
#report_violations -verbose -app {lint design} -file report_lint.txt
#report_violations -app {lint design} -file report_lint.csv -csv_report default
#report_constant_reg_srcs -file const_reg_srcs.rpt
report_violations -tag {IPDW} -file ./reports/report_lint.csv -csv_report default

# Saving Session
save_session -session pe_mac

start_gui
#exit
