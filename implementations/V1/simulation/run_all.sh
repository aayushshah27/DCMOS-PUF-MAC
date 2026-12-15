#!/usr/bin/env bash
# Reproduce the delay-injected RO-PUF and CRO-PUF simulation sweeps.
# Requirements: Icarus Verilog (iverilog/vvp), Python 3.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SIM="$ROOT/simulation"
DATA="$SIM/data"
mkdir -p "$DATA" "$SIM/build"
NCHIP_UNIQ=40
NCHIP_REL=20
CONDS="1 2 3 4 5 6"
WIN=20000
NCH=256

command -v iverilog >/dev/null || { echo "iverilog not found" >&2; exit 1; }
command -v vvp >/dev/null || { echo "vvp not found" >&2; exit 1; }
command -v python3 >/dev/null || { echo "python3 not found" >&2; exit 1; }

echo "Compiling simulation models..."
iverilog -g2012 -o "$SIM/build/ro.vvp" "$SIM/ro/ro_puf.v" "$SIM/ro/tb_ro.v"
iverilog -g2012 -o "$SIM/build/cro.vvp" "$SIM/cro/cro_puf.v" "$SIM/cro/tb_cro.v"

sweep() {
  local dir="$1" vvpfile="$2" outfile="$3"
  : > "$outfile"
  for s in $(seq 1 "$NCHIP_UNIQ"); do
    (cd "$dir" && vvp "$vvpfile" +seed="$s" +temp=0 +nch="$NCH" +win="$WIN") >> "$outfile" 2>/dev/null
  done
  for s in $(seq 1 "$NCHIP_REL"); do
    for t in $CONDS; do
      (cd "$dir" && vvp "$vvpfile" +seed="$s" +temp="$t" +nch="$NCH" +win="$WIN") >> "$outfile" 2>/dev/null
    done
  done
}

echo "Running RO-PUF sweep..."
sweep "$SIM/ro" "$SIM/build/ro.vvp" "$DATA/ro_data.txt"
echo "Running CRO-PUF sweep..."
sweep "$SIM/cro" "$SIM/build/cro.vvp" "$DATA/cro_data.txt"
echo
echo "Calculating metrics..."
python3 "$SIM/analyze.py" "$DATA/ro_data.txt" "RO-PUF (delay-injected simulation)"
python3 "$SIM/analyze.py" "$DATA/cro_data.txt" "CRO-PUF (delay-injected simulation)"
