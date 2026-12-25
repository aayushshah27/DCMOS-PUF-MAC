"""Fetch pinned PYNQ-Z2 input files and reproduce the three baseline XML files."""
import hashlib
from pathlib import Path
import re
import urllib.request

revision = "e02d6a3866b5465218f777168cdc51344ac94e07"
url = f"https://raw.githubusercontent.com/xupsh/pynq-supported-board-file/{revision}/pynq-z2/A.0/"
folder = Path(__file__).resolve().parent / "boards/pynq-z2/A.0"
expected = {
    "board.xml": "389d884af4f1f3e3a8334981d732f41cf4ad88825ed171297865a2508b61f85a",
    "part0_pins.xml": "7c1d4c8db6dc9468d2edf2fed14af94e349d5354cdf3d7a172826cdb30f65fa5",
    "preset.xml": "1bc49a162917e214b1c25fbf69b4743e05d7498866bd2e0be19b1a434b360aa0",
}


def adjust_preset(t):
    # DDR board trace values from the Xilinx PYNQ v3.0.1 base design.
    # GP0 clock is supplied by the clock wizard. Allow BD propagation.
    t=re.sub(r'(?m)^ *<user_parameter name="CONFIG\.PCW_M_AXI_GP0_FREQMHZ" value="10"/> *\n','',t)
    for param,old,new in [["PCW_UIPARAM_DDR_DQS_TO_CLK_DELAY_0","-0.051","0.040"],["PCW_UIPARAM_DDR_DQS_TO_CLK_DELAY_1","-0.006","0.058"],["PCW_UIPARAM_DDR_DQS_TO_CLK_DELAY_2","-0.009","0.000"],["PCW_UIPARAM_DDR_DQS_TO_CLK_DELAY_3","-0.033","0.000"],["PCW_UIPARAM_DDR_BOARD_DELAY0","0.279","0.223"],["PCW_UIPARAM_DDR_BOARD_DELAY1","0.260","0.212"],["PCW_UIPARAM_DDR_DQS_0_LENGTH_MM","32.14","15.6"],["PCW_UIPARAM_DDR_DQS_1_LENGTH_MM","31.12","18.8"],["PCW_UIPARAM_DDR_DQ_0_LENGTH_MM","32.2","16.5"],["PCW_UIPARAM_DDR_DQ_1_LENGTH_MM","31.08","18"],["PCW_UIPARAM_DDR_CLOCK_0_LENGTH_MM","27.95","25.8"],["PCW_UIPARAM_DDR_CLOCK_1_LENGTH_MM","27.95","25.8"],["PCW_PACKAGE_DDR_DQS_TO_CLK_DELAY_0","-0.051","0.040"],["PCW_PACKAGE_DDR_DQS_TO_CLK_DELAY_1","-0.006","0.058"],["PCW_PACKAGE_DDR_BOARD_DELAY0","0.279","0.223"],["PCW_PACKAGE_DDR_BOARD_DELAY1","0.260","0.212"]]:
        name=f'name="CONFIG.{param}" value='
        assert name+'"'+old+'"' in t or name+'"'+new+'"' in t,param
        t=t.replace(name+'"'+old+'"',name+'"'+new+'"')
    return t.replace("\n", "\r\n")


def prepare():
    folder.mkdir(exist_ok=True, parents=True)
    for name, digest in expected.items():
        target = folder / name
        if target.exists():
            if hashlib.sha256(target.read_bytes()).hexdigest() != digest:
                raise ValueError(f"Unexpected existing file {target}. Use a clean checkout.")
            continue
        with urllib.request.urlopen(url + name, timeout=30) as response:
            text = response.read().decode("utf-8").replace("\r\n", "\n")
        # Match the exact line endings and terminal blank line used by the build.
        text = text.rstrip("\n") + "\n\n"
        if name == "preset.xml":
            text = adjust_preset(text)
        data = text.encode("utf-8")
        if hashlib.sha256(data).hexdigest() != digest:
            raise ValueError(f"Baseline checksum mismatch for {name}")
        target.write_bytes(data)
    print("Verified all three PYNQ-Z2 board XML files.")


if __name__ == "__main__":
    prepare()
