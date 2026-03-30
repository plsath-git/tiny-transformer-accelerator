#!/tools/oss/etc/bash

xrun -64bit \
    -partialdesign \
    -ppe \
    -simvisargs "-schematic -input schematic_fill.tcl" \
    -gui \
    -linedebug \
    -sv \
    -v93 \
    -timescale 1ps/1ps \
    -smartorder \
    -define DC \
    -define cln03p \
    -incdir ../../rtl/compute \
    -y ../../rtl/compute \
    -v /lab/libraries/avago/digital/cln03ffp_MH143/tsmc3ffp_sc05t0750v.Rev_v1.0.7/verilog/tsmc3ffp_sc05t0750v.v \
    -v /lab/libraries/avago/digital/cln03ffp_MH143/tsmc3ffp_sc05t0750v.Rev_v1.0.7/verilog/udp.u \
    ../../rtl/compute/pe_mac.v \
    -top pe_mac
