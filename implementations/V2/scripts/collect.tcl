# Run in Vivado Tcl Console AFTER programming lab puf.bit AND associating puf.ltx.
# source scripts/collect.tcl
# collect_puf measurements.csv BOARD_SERIAL CRO BITSTREAM_SHA256 100 nominal
# For each board use EXACT SAME bitstream/placement. New build != new chip.
proc one_probe {vio suffix} {
    # LTX usually names probes after HDL nets, not probe_inN/probe_outN.
    set aliases [dict create probe_out0 {reset} probe_out1 {start} probe_out2 {challenge} \
        probe_in0 {response} probe_in1 {valid} probe_in2 {overflow} \
        probe_in3 {busy} probe_in4 {done} probe_in5 {active active_challenge} \
        probe_in6 {ca counts_a} probe_in7 {cb counts_b}]
    set ps {}
    foreach p [get_hw_probes -of_objects $vio] {
        set name [get_property NAME $p]
        regsub {\[.*\]$} $name {} name
        set tail [lindex [split $name /] end]
        if {$tail eq $suffix || $tail in [dict get $aliases $suffix]} {lappend ps $p}
    }
    if {[llength $ps]!=1} {
        error "Expected one probe $suffix; found $ps. Inspect get_hw_probes and update aliases to exact LTX names."
    }
    return [lindex $ps 0]
}
proc put_probe {vio suffix hex} {
    set p [one_probe $vio $suffix]
    set_property OUTPUT_VALUE_RADIX HEX $p
    set_property OUTPUT_VALUE $hex $p
    commit_hw_vio $p
}
proc get_probe_int {vio suffix} {
    set p [one_probe $vio $suffix]
    set_property INPUT_VALUE_RADIX HEX $p
    set value [get_property INPUT_VALUE $p]
    set value [string map {_ ""} $value]
    if {![regexp {^[0-9a-fA-F]+$} $value]} {error "Non-hex/unknown probe $suffix: $value"}
    return [expr 0x$value]
}
proc collect_puf {path board arch build repeats condition} {
    if {$repeats<1 || $arch ni {RO CRO}} {error "Invalid repeats/arch"}
    foreach label [list $board $build $condition] {
        if {![regexp {^[A-Za-z0-9_.-]+$} $label]} {error "Use simple labels without CSV punctuation"}
    }
    if {[file exists $path]} {error "Output already exists; choose a new CSV filename"}
    set vs [get_hw_vios -filter {CELL_NAME =~ *vio*}]
    if {[llength $vs]!=1} {error "Select one programmed puf_lab VIO; found $vs"}
    set v [lindex $vs 0]
    set fp [open $path w]
    puts $fp "board_id,architecture,build_id,condition,trial,challenge,response,valid_mask,overflow_mask,count_a,count_b,source"
    put_probe $v probe_out1 0
    put_probe $v probe_out0 1
    after 10
    put_probe $v probe_out0 0
    try {
        for {set c 0} {$c<256} {incr c} {
            for {set t 0} {$t<$repeats} {incr t} {
                put_probe $v probe_out2 [format %02X $c]
                put_probe $v probe_out1 1
                after 2
                put_probe $v probe_out1 0
                set deadline [expr {[clock milliseconds]+3000}]
                while {1} {
                    refresh_hw_vio $v
                    if {[get_probe_int $v probe_in4]} {break}
                    if {[clock milliseconds]>$deadline} {error "Measurement timeout"}
                    after 1
                }
                if {[get_probe_int $v probe_in5]!=$c} {error "Challenge echo mismatch"}
                set r [get_probe_int $v probe_in0]
                set valid [get_probe_int $v probe_in1]
                set ov [get_probe_int $v probe_in2]
                set a [get_probe_int $v probe_in6]
                set b [get_probe_int $v probe_in7]
                set aa {}; set bb {}
                for {set k 0} {$k<8} {incr k} {
                    lappend aa [expr {($a>>(24*$k)) & 0xFFFFFF}]
                    lappend bb [expr {($b>>(24*$k)) & 0xFFFFFF}]
                }
                # Identifiers/condition must not contain commas/newlines.
                puts $fp "$board,$arch,$build,$condition,$t,$c,$r,$valid,$ov,[join $aa ;],[join $bb ;],hardware"
            }
            flush $fp
            puts "Challenge $c/255 saved"
        }
    } finally {close $fp}
}
