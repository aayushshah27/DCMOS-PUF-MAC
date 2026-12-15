# Run from the project root: vivado -mode batch -source scripts/build_reports.tcl
set part xc7z020clg400-1
file mkdir reports
proc build {top src} {
    global part
    puts "\n========== $top =========="
    read_verilog $src
    synth_design -top $top -part $part -generic NBLK=2
    read_xdc constraints/pynq_z2.xdc
    report_utilization -file reports/${top}_util.rpt
    report_power       -file reports/${top}_power.rpt
    puts "SUMMARY $top : [report_utilization -return_string]"
    close_design
}
build ro_puf_top  rtl/ro_puf_hw.v
build cro_puf_top rtl/cro_puf_hw.v
puts "DONE"
