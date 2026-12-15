## PYNQ-Z2 (xc7z020clg400-1) constraints
## 125 MHz system clock
set_property -dict {PACKAGE_PIN H16 IOSTANDARD LVCMOS33} [get_ports clk]
create_clock -period 8.000 -name sys_clk [get_ports clk]

## ---- CRITICAL: allow the ring-oscillator combinational loops ----
## Without this, implementation errors out on the RO feedback loops.
set_property ALLOW_COMBINATORIAL_LOOPS TRUE [get_nets -hier -filter {NAME =~ *ro_loop*}]
set_property ALLOW_COMBINATORIAL_LOOPS TRUE [get_nets -hier -filter {NAME =~ *cro_loop*}]

## ---- Example board-demo pins (uncomment + adapt for a switch/LED top) ----
## Slide switches  SW0, SW1
# set_property -dict {PACKAGE_PIN M20 IOSTANDARD LVCMOS33} [get_ports {challenge[0]}]
# set_property -dict {PACKAGE_PIN M19 IOSTANDARD LVCMOS33} [get_ports {challenge[1]}]
## Push-buttons BTN0 (en), BTN1 (reset)
# set_property -dict {PACKAGE_PIN D19 IOSTANDARD LVCMOS33} [get_ports en]
# set_property -dict {PACKAGE_PIN D20 IOSTANDARD LVCMOS33} [get_ports reset]
## LEDs LD0..LD3  (response bits)
# set_property -dict {PACKAGE_PIN R14 IOSTANDARD LVCMOS33} [get_ports {response[0]}]
# set_property -dict {PACKAGE_PIN P14 IOSTANDARD LVCMOS33} [get_ports {response[1]}]
