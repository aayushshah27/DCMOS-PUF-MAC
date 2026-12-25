report_utilization -name V41_Board_Utilization
report_drc -ruledeck bitstream_checks -name V41_Bitstream_DRC
foreach tag {held_flags_reg shadow_acc_reg} {
    set endpoints [get_pins -hier -quiet -filter "NAME =~ core/*${tag}*/D"]
    if {[llength $endpoints]} {report_timing -to $endpoints -delay_type max -max_paths 8 -path_type full_clock_expanded -name V41_$tag}
}
report_timing_summary -delay_type min_max -max_paths 10 -report_unconstrained -name V41_Board_Timing
puts "GUI_READY [get_property STATUS [get_runs impl_1]]"
