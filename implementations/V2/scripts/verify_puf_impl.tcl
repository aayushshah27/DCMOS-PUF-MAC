# Run after: launch_runs impl_1 -to_step route_design ; wait_on_run impl_1
# Only when every gate below passes, run:
#   launch_runs impl_1 -to_step write_bitstream -jobs 8 ; wait_on_run impl_1
open_run impl_1
set root [file normalize [file join [get_property DIRECTORY [current_project]] .. ..]]
set out  [file join $root build demo_cro verify]
file mkdir $out
set fail 0
proc gate {ok msg} {
    upvar fail fail
    if {$ok} {puts "PASS: $msg"} else {puts "FAIL: $msg"; incr fail}
}

# 1. clocks: refclk + one roclk per counter
set clks [get_clocks -quiet]
report_clocks -file [file join $out clocks.rpt]
set nro [llength [get_clocks -quiet roclk_*]]
set nctr [llength [get_pins -hier -filter {NAME =~ *counter_?/overflow_reg/C}]]
gate [expr {$nro == $nctr && $nro > 0}] "$nro roclk clocks for $nctr counters"

# 2. nothing unclocked / unconstrained that we did not decide on
set ct [check_timing -verbose -return_string -file [file join $out check_timing.rpt]]
puts $ct
report_methodology -file [file join $out methodology.rpt]

# 3. timing: setup and hold on every clock, incl. roclk
report_timing_summary -report_unconstrained -max_paths 10 -file [file join $out timing_summary.rpt]
report_clock_interaction -file [file join $out clock_interaction.rpt]
report_exceptions -ignored -file [file join $out exceptions_ignored.rpt]
report_timing -delay_type min -from [get_clocks roclk_*] -to [get_clocks roclk_*] -max_paths 20 -file [file join $out roclk_hold.rpt]
report_timing -delay_type max -from [get_clocks roclk_*] -to [get_clocks roclk_*] -max_paths 20 -file [file join $out roclk_setup.rpt]
report_clock_networks -file [file join $out clock_networks.rpt]
set ws [get_timing_paths -quiet -max_paths 1 -setup]
set wh [get_timing_paths -quiet -max_paths 1 -hold]
gate [expr {[llength $ws] && [get_property SLACK $ws] >= 0}] "worst setup slack [expr {[llength $ws] ? [get_property SLACK $ws] : {n/a}}]"
gate [expr {[llength $wh] && [get_property SLACK $wh] >= 0}] "worst hold  slack [expr {[llength $wh] ? [get_property SLACK $wh] : {n/a}}]"

# 4. DRC: LUTLP-1 must be gone; LUTLP-2 (allowed) must equal the number of rings
report_drc -file [file join $out drc.rpt]
report_drc -checks {LUTLP-1 LUTLP-2} -file [file join $out drc_loops.rpt]
puts "Inspect $out/drc_loops.rpt: expect 0 x LUTLP-1 and $nctr x LUTLP-2"

# 5. CDC: read the full list; every unsafe/unknown entry must map to the three
#    intended crossings (clear->CLR, counts->first meta stage, enable gating).
report_cdc -details -file [file join $out cdc.rpt]
report_clock_utilization -file [file join $out clock_utilization.rpt]

puts "----------------------------------------------------------------"
if {$fail} {puts "VERIFY: $fail gate(s) FAILED -- do not generate a bitstream"} else {puts "VERIFY: scripted gates passed -- now READ $out/*.rpt before write_bitstream"}
