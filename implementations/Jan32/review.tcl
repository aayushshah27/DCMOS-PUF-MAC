set root [file dirname [file normalize [info script]]]
cd $root
set_param board.repoPaths [list $root/boards]
open_checkpoint $root/design/jan.runs/impl_1/pynq_mac_routed.dcp
report_timing_summary -delay_type min_max -name January_locked_review
proc wait_for_release {stage} {
    global root
    if {![file exists $root/$stage.ready]} {after 3000 [list wait_for_release $stage];return}
    if {[catch {uplevel #0 [list source $root/$stage.tcl]} problem]} {puts "REVIEW_ERROR $problem"; puts $::errorInfo}
}
after 2500 {wait_for_release image}
set rpt $root/reports
set mapped [dict create]
foreach p [get_pins -hier -filter {NAME =~ core/lanes/*/acc_reg*/D || NAME =~ core/lanes/*/shadow_acc_reg*/D}] {
    set name [get_property NAME $p]
    if {[regexp {gen_mac\[([0-9]+)\].*\/(shadow_acc_reg|acc_reg)\[([0-9]+)\]/D$} $name -> lane kind bit]} {
        dict set mapped $lane $bit $kind [get_property NAME [get_nets -of_objects $p]]
    }
}
set csv [open $rpt/pairs.csv w]
puts $csv "lane,bit,main_d,shadow_d,same"
set nets {}
set count 0
for {set j 0} {$j<32} {incr j} {
    for {set k 0} {$k<24} {incr k} {
        set a [dict get $mapped $j $k acc_reg]
        set b [dict get $mapped $j $k shadow_acc_reg]
        set ok [expr {$a ne "" && $a eq $b}]
        puts $csv "$j,$k,$a,$b,$ok"
        lappend nets $a
        incr count $ok
    }
}
close $csv
puts "CHECKPOINT_PAIRS $count unique [llength [lsort -unique $nets]]"
puts "CHECKPOINT_READY"
