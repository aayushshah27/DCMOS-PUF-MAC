# Input reference and PSCLK. Internal output clocks are auto-derived by Vivado.
# Dedicated experiment only. No board pins or board-level timing claims.
create_clock -period 10.000 -name ref100 [get_ports ref100]
