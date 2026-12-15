# Run from the project root: vivado -mode batch -source scripts/gen_bitstream.tcl
set part xc7z020clg400-1
file mkdir reports
file mkdir bitstream
read_verilog rtl/cro_puf_hw.v
read_verilog rtl/cro_demo.v
read_xdc constraints/pynq_z2_demo.xdc
synth_design -top cro_demo -part $part
opt_design
place_design
route_design
report_utilization -file reports/demo_util.rpt
write_bitstream -force bitstream/cro_demo.bit
puts "DONE -> bitstream/cro_demo.bit"
