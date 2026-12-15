# =============================================================================
# puf_physical.tcl -- PUF-specific physical + timing constraints
#
# Read as an UNMANAGED constraints Tcl (read_xdc -unmanaged) in IMPLEMENTATION
# only (USED_IN_SYNTHESIS false), AFTER pynq_z2_demo.xdc (PROCESSING_ORDER LATE).
# It needs the post-synthesis netlist (hierarchy kept) so it must not run in
# synthesis. It replaces scripts/physical_constraints.tcl.
#
# Differences from the old script (see the write-up):
#   * ALLOW_COMBINATORIAL_LOOPS only on the ring-oscillator nets.
#   * CLOCK_DEDICATED_ROUTE FALSE removed (place/route passed without it).
#   * roclk clocks are created on the oscillator's LUT OUTPUT pin, not on the
#     25 register clock pins, so fabric clock latency/skew is actually timed.
#   * Refclk-side control signals that only feed the rings are false-pathed
#     (the old file only had a comment for this).
# =============================================================================

# Provisional UPPER BOUND on oscillator frequency. It is a claim, not a result:
# verify with on-board counts (f = count / (WINDOW_CYCLES * 8 ns)) and with the
# counter fmax sweep in the write-up.  4.000 ns = 250 MHz.
set puf_ro_period_ns 4.000

# --- discover the objects ----------------------------------------------------
set puf_ctr_clk_pins [lsort [get_pins -quiet -hier -filter {NAME =~ *counter_?/overflow_reg/C}]]
if {[llength $puf_ctr_clk_pins] == 0} {
    error "puf_physical: no edge-counter registers found (hierarchy flattened or names changed?)"
}

# --- 1. intentional combinatorial loops: ring-oscillator nets ONLY -----------
set puf_rings [get_nets -quiet -hier -filter {NAME =~ */bit_cell*.bank_?/*/ring_node*}]
if {[llength $puf_rings] < [llength $puf_ctr_clk_pins]} {
    error "puf_physical: found [llength $puf_rings] ring nets for [llength $puf_ctr_clk_pins] oscillators"
}
set_property ALLOW_COMBINATORIAL_LOOPS TRUE $puf_rings

# --- 2. one clock per oscillator, defined at the LUT driving the counter -----
set puf_n 0
foreach cpin $puf_ctr_clk_pins {
    set cnet [get_nets -of_objects $cpin]
    set drv  [get_pins -quiet -leaf -of_objects $cnet -filter {DIRECTION == OUT}]
    if {[llength $drv] != 1} {
        error "puf_physical: expected exactly one driver for $cnet, got [llength $drv]"
    }
    create_clock -name roclk_$puf_n -period $puf_ro_period_ns $drv
    puts "INFO puf_physical: roclk_$puf_n  period=$puf_ro_period_ns ns  driver=$drv  (counter clock pin: $cpin)"
    incr puf_n
}

# --- 3. refclk-side control that only drives the (stopped) rings -------------
# run_ro / challenge registers change only while the rings are stopped. They
# reach the oscillator LUTs, where Vivado infers clock-gating checks against the
# roclk clocks; those checks are meaningless (asynchronous by protocol).
set puf_ctrl [get_cells -quiet -hier -filter {NAME =~ */run_ro_reg || NAME =~ */ch_reg*}]
set puf_ring_luts [get_cells -quiet -hier -filter {IS_PRIMITIVE && (NAME =~ *cro_bank.ro/* || NAME =~ *ro_bank.bank*.ro/*)}]
if {[llength $puf_ctrl] > 0 && [llength $puf_ring_luts] > 0} {
    set_false_path -from $puf_ctrl -to [get_pins -of_objects $puf_ring_luts -filter {DIRECTION == IN}]
}

# --- 4. asynchronous clear of the counters ----------------------------------
# Asserted/released by clear_ro (refclk) while rings are stopped: >= SETTLE_CYCLES
# of refclk between clear release and run_ro.
set puf_clr_src [get_cells -quiet -hier -filter {NAME =~ */clear_ro_reg*}]
set puf_clr_pins [get_pins -quiet -hier -filter {NAME =~ *counter_?/*_reg*/CLR}]
if {[llength $puf_clr_src] > 0 && [llength $puf_clr_pins] > 0} {
    set_false_path -from $puf_clr_src -to $puf_clr_pins
}

# --- 5. first synchroniser stage of the stopped-bus count transfer -----------
# Only the first stage is waived; second stages stay timed.
set puf_meta [get_cells -quiet -hier -filter {NAME =~ *a_meta_reg* || NAME =~ *b_meta_reg*}]
if {[llength $puf_meta] > 0} {
    set_false_path -to [get_pins -of_objects $puf_meta -filter {REF_PIN_NAME == D}]
}

puts "INFO puf_physical: $puf_n oscillator clocks, [llength $puf_rings] ring nets allowed"
