# One immutable file for every board, from the reviewed placement only.
set root [file dirname [file normalize [info script]]]
after 10000 {wait_for_release checkagain}
if {[file exists $root/pynq_mac.bit]} {error "Image already exists"}
if {$count!=768 || [llength [lsort -unique $nets]]!=768} {error "Check MAC sharing"}
if {[get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]<0 || [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]<0} {error "Initial setting timing failed"}
if {[llength [get_cells -quiet -hier -filter {REF_NAME =~ DSP48*}]]} {error "Unexpected DSP"}
lock_design -level routing
set placed [get_cells -hier -filter {IS_PRIMITIVE == 1 && IS_LOC_FIXED == 1}]
set routes [get_nets -hier -filter {IS_ROUTE_FIXED == 1}]
puts "LOCKED_CELLS [llength $placed] LOCKED_NETS [llength $routes]"
if {[llength $placed]<1000 || [llength $routes]<1000} {error "Check placement/routing locks"}
write_checkpoint -force $root/locked.dcp
set f [open $root/reports/placed_cells.csv w]
puts $f "cell,loc,bel,fixed"
foreach name [get_property NAME $placed] loc [get_property LOC $placed] bel [get_property BEL $placed] {
    puts $f "$name,$loc,$bel,1"
}
close $f
report_route_status -file $root/reports/locked_route.rpt
write_bitstream $root/pynq_mac.bit
puts "JAN_BOARD_IMAGE [file size $root/pynq_mac.bit]"
report_timing_summary -delay_type min_max -name Locked_32_MAC_timing
