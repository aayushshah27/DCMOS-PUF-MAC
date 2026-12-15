# Run from the project root: vivado -mode batch -source scripts/power_impl.tcl
set part xc7z020clg400-1
file mkdir reports
proc build {top src} {
    global part
    puts "\n========== $top =========="
    read_verilog $src
    synth_design -top $top -part $part -generic NBLK=2
    read_xdc constraints/pynq_z2.xdc
    # Allow implementation without a complete pinout; no bitstream is written here.
    set_property SEVERITY {Warning} [get_drc_checks NSTD-1]
    set_property SEVERITY {Warning} [get_drc_checks UCIO-1]
    opt_design
    place_design
    route_design
    # Assumed oscillator activity used for the power estimate.
    set osc [get_nets -hier -filter {NAME =~ *_loop*}]
    if {[llength $osc] > 0} {
        set_switching_activity -signal_rate 500 -static_probability 0.5 $osc
        puts "SET ACTIVITY on [llength $osc] oscillator nets"
    } else {
        puts "WARNING: no oscillator nets matched *_loop*"
    }
    report_utilization -file reports/${top}_util_impl.rpt
    report_power       -file reports/${top}_power_impl.rpt
    close_design
}
build ro_puf_top  rtl/ro_puf_hw.v
build cro_puf_top rtl/cro_puf_hw.v
puts "DONE"
