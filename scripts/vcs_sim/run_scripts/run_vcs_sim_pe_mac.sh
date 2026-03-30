#!/usr/bin/env bash

set -e

# ------------------------------------------------------------
# Help message
# ------------------------------------------------------------
print_help() {
cat << EOF

Usage:
  ./run_vcs_sim_pe_mac.sh <test> [cycles]

Tests:
  reset            Run reset test
  directed         Run directed MAC tests
  random <cycles>  Run random test (default cycles = 1000)
  clean            Remove build & simulation files

Examples:
  ./run_vcs_sim_pe_mac.sh reset
  ./run_vcs_sim_pe_mac.sh directed
  ./run_vcs_sim_pe_mac.sh random 5000
  ./run_vcs_sim_pe_mac.sh clean

EOF
}

# Show help if no args
if [[ $# -eq 0 ]]; then
  print_help
  exit 0
fi

# ------------------------------------------------------------
# Clean option
# ------------------------------------------------------------
if [[ "$1" == "clean" ]]; then
  rm -rf simv* csrc ucli.key *.vpd *.fsdb DVEfiles logs waves
  echo "Clean complete."
  exit 0
fi

# ------------------------------------------------------------
# Config
# ------------------------------------------------------------
TOP=pe_mac_tb_top
FILELIST=run_scripts/filelist_pe_mac.f

TEST=$1
NCYCLES=${2:-1000}

BUILD=simv
LOGDIR=logs
WAVEDIR=waves

mkdir -p "$LOGDIR" "$WAVEDIR"

echo "Running TEST=$TEST NCYCLES=$NCYCLES"

# ------------------------------------------------------------
# Optional Verdi PLI
# ------------------------------------------------------------
VCS_PLI_ARGS=()
if [[ -n "${VERDI_HOME:-}" ]]; then
  VCS_PLI_ARGS=(-P "${VERDI_HOME}/share/PLI/VCS/LINUX64/novas.tab" \
                   "${VERDI_HOME}/share/PLI/VCS/LINUX64/pli.a")
fi

# ------------------------------------------------------------
# Compile
# ------------------------------------------------------------
vcs +libext+.v+.sv+.svh \
    -full64 -sverilog \
    -timescale=1ns/1ps \
    -debug_access+all \
    -lca \
    -kdb \
    -f "$FILELIST" \
    "${VCS_PLI_ARGS[@]}" \
    -l "$LOGDIR/compile.log" \
    -o "$BUILD"

# ------------------------------------------------------------
# Run simulation
# ------------------------------------------------------------
./"$BUILD" \
    +TEST="$TEST" \
    +NCYCLES="$NCYCLES" \
    -l "$LOGDIR/run_${TEST}.log"

echo "Simulation completed."
