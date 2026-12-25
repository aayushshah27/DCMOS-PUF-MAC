"""Exercise the GPIO interface and Python transactions without Vivado or a board."""
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory
import sys

root = Path(__file__).resolve().parent
sources = [root / "rtl" / f for f in ("mac_puf_top_v4.v", "mac_puf_array_v4.v", "mac_control.v")]


def main():
    with TemporaryDirectory() as directory:
        run([sys.executable, "-B", root / "verify_driver.py"], cwd=directory, check=True)
        for tb in ("control_tb", "driver_tb"):
            image = tb + ".vvp"
            run(["iverilog", "-g2012", "-s", tb, "-o", image, *sources, root / (tb + ".sv")],
                cwd=directory, check=True)
            run(["vvp", image], cwd=directory, check=True, timeout=120)


if __name__ == "__main__":
    main()
