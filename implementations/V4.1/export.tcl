# Export from a routed project. Keep Vivado's native DRC severities.
set here [file dirname [file normalize [info script]]]
set out $here/release
file mkdir $out
report_route_status -file $out/route.rpt
report_timing_summary -delay_type min_max -max_paths 10 -report_unconstrained -file $out/timing.rpt
report_clocks -file $out/clocks.rpt
report_clock_interaction -file $out/interaction.rpt
report_utilization -file $out/utilization.rpt
report_utilization -hierarchical -file $out/hierarchy.rpt
report_drc -ruledeck bitstream_checks -file $out/bitstream_drc.rpt
write_checkpoint -force $out/pynq_mac_routed.dcp
write_verilog -force -mode funcsim $out/routed.v
set wns [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
set whs [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
puts "ROUTED_SLACK setup=$wns hold=$whs"
set a [get_pins -hier -filter {NAME =~ core/lanes/*/acc_reg*/C}]
set b [get_pins -hier -filter {NAME =~ core/lanes/*/shadow_acc_reg*/C}]
puts "MAC_Q main=[llength $a] shadow=[llength $b]"
if {[llength $a]!=96 || [llength $b]!=96} {error "Check lane names"}
set m [get_clocks -of_objects [lindex $a 0]]
set s [get_clocks -of_objects [lindex $b 0]]
puts "CLOCKS $m [get_property WAVEFORM $m] $s [get_property WAVEFORM $s]"
foreach mode {max min} {
    foreach {name src dst} [list main $m $m main_shadow $m $s shadow_main $s $m shadow $s $s] {
        report_timing -from $src -to $dst -delay_type $mode -max_paths 5 -path_type full_clock_expanded -file $out/${name}_$mode.rpt
    }
    foreach tag {shadow_acc_reg held_flags_reg held_main_reg held_shadow_reg} {
        set pins [get_pins -hier -quiet -filter "NAME =~ core/*${tag}*/D"]
        if {[llength $pins]} {report_timing -to $pins -delay_type $mode -max_paths 8 -path_type full_clock_expanded -file $out/${tag}_$mode.rpt}
    }
}
set good 0
set fh [open $out/shared.csv w]
puts $fh "lane,bit,main_d,shadow_d,same"
for {set k 0} {$k<4} {incr k} {
    for {set i 0} {$i<24} {incr i} {
        set root [format {core/lanes/gen_mac[%d].u_mac} $k]
        set p1 [format {%s/acc_reg[%d]/D} $root $i]
        set p2 [format {%s/shadow_acc_reg[%d]/D} $root $i]
        set n1 [get_nets -of_objects [get_pins -hier -filter "NAME == \"$p1\""]]
        set n2 [get_nets -of_objects [get_pins -hier -filter "NAME == \"$p2\""]]
        set match [expr {$n1 ne "" && $n1 eq $n2}]
        incr good $match
        puts $fh "$k,$i,$n1,$n2,$match"
    }
}
close $fh
puts "SHARED_PAIRS $good"
if {$good!=96} {error "Shared net check failed"}
if {[llength [get_cells -quiet -hier -filter {REF_NAME =~ DSP48*}]]} {error "Unexpected DSP"}
if {$wns < 0 || $whs < 0} {error "Check timing before export"}
if {abs([get_property PERIOD $m]-20)>0.002 || abs([get_property PERIOD $s]-20)>0.002 || abs([lindex [get_property WAVEFORM $s] 0]-[lindex [get_property WAVEFORM $m] 0]-10)>0.002} {error "Verify phase"}
write_bitstream -force $out/mac_v41.bit
file copy -force $here/design/control.gen/sources_1/bd/system/hw_handoff/system.hwh $out/mac_v41.hwh
puts "BITSTREAM_READY [file size $out/mac_v41.bit]"
