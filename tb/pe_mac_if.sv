`timescale 1ns/1ps

interface pe_mac_if #(
  parameter int DATA_W = 8,
  parameter int WGT_W  = 8,
  parameter int ACC_W  = 32
);

  logic clk;
  logic rst_n;

  logic signed [DATA_W-1:0] a_in;
  logic signed [WGT_W-1:0]  b_in;
  logic en_mac;
  logic load_weight;
  logic clear_acc;

  logic signed [DATA_W-1:0] a_out;
  logic signed [WGT_W-1:0]  b_out;
  logic signed [ACC_W-1:0]  acc_out;

  // Drive on posedge, sample on posedge
  clocking cb_drv @(posedge clk);
    output a_in, b_in, en_mac, load_weight, clear_acc, rst_n;
    input  a_out, b_out, acc_out;
  endclocking

  clocking cb_mon @(posedge clk);
    input a_in, b_in, en_mac, load_weight, clear_acc, rst_n;
    input a_out, b_out, acc_out;
  endclocking

  modport drv (clocking cb_drv, input clk);
  modport mon (clocking cb_mon, input clk);

endinterface
