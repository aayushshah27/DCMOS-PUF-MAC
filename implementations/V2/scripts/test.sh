#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p results
python3 -m unittest discover -s sim -p 'test_*.py' -v
iverilog -g2012 -s tb_counter -o results/counter.vvp rtl/puf_edge_counter.v sim/tb_counter.sv
vvp results/counter.vvp
for arch in CRO RO; do
    args=(-DSIM_MODEL)
    if [ "$arch" = RO ]; then args+=(-DTEST_RO); fi
    iverilog -g2012 "${args[@]}" -s tb_core -o "results/${arch}.vvp" \
        rtl/puf_oscillator.v rtl/puf_bank.v rtl/puf_edge_counter.v rtl/puf_core.v sim/tb_core.sv
    vvp "results/${arch}.vvp"
done
iverilog -g2012 -DSIM_MODEL -s tb_flags -o results/flags.vvp \
    rtl/puf_oscillator.v rtl/puf_bank.v rtl/puf_edge_counter.v rtl/puf_core.v sim/tb_flags.sv
vvp results/flags.vvp
for top in puf_demo puf_lab; do
    for cro in 0 1; do
        iverilog -g2012 -Wall -t null -s "$top" -P "${top}.CRO=${cro}" \
            rtl/*.v sim/primitive_stubs.v
    done
done
printf 'PASS: physical primitive branch elaborates for demo/lab x RO/CRO (not Vivado synthesis)\n'
