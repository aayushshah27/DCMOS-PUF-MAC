# In-memory only (does not modify the routed checkpoint on disk).
# Run on the opened routed design (open_run impl_1). Finds how fast the routed
# counters can be clocked. This is a CAPABILITY of the counters; the actual
# oscillator frequency must still be shown to be below it (on-board counts).
set rcl [get_clocks roclk_*]
foreach p {4.0 3.5 3.0 2.5 2.0} {
    foreach c $rcl {
        create_clock -name [get_property NAME $c] -period $p [get_property SOURCE_PINS $c]
    }
    set tp [get_timing_paths -quiet -setup -max_paths 1 -from [get_clocks roclk_*] -to [get_clocks roclk_*]]
    set s [expr {[llength $tp] ? [get_property SLACK $tp] : "n/a"}]
    puts [format "period %.3f ns (%.0f MHz): worst roclk setup slack = %s" $p [expr {1000.0/$p}] $s]
}
puts "Re-open the run (close_design; open_run impl_1) to restore the real constraints."
