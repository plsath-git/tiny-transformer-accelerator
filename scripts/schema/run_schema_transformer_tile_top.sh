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
    -incdir ../../rtl/top \
    -incdir ../../rtl/common \
    -incdir ../../rtl/compute \
    -incdir ../../rtl/interconnect \
    -incdir ../../rtl/memory \
    -y ../../rtl/top \
    -y ../../rtl/common \
    -y ../../rtl/compute \
    -y ../../rtl/interconnect \
    -y ../../rtl/memory \
    -v /lab/libraries/avago/digital/cln03ffp_MH143/tsmc3ffp_sc05t0750v.Rev_v1.0.7/verilog/tsmc3ffp_sc05t0750v.v \
    -v /lab/libraries/avago/digital/cln03ffp_MH143/tsmc3ffp_sc05t0750v.Rev_v1.0.7/verilog/udp.u \
    ../../rtl/compute/mac_cell.v \
    ../../rtl/interconnect/axi_lite_slave.v \
    ../../rtl/memory/sram_ctrl.v \
    ../../rtl/memory/sram_bank.v \
    ../../rtl/interconnect/dma_engine.v \
    ../../rtl/compute/mac_array.v \
    ../../rtl/memory/address_generator.v \
    ../../rtl/top/transformer_tile_top.v \
    -top transformer_tile_top
