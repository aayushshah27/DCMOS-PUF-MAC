"""PYNQ-Z2 control overlay. Importing this module does not program the FPGA."""
from pathlib import Path
import argparse
import csv
import hashlib
import os
import random
import time

HERE = Path(__file__).resolve().parent
SIGNATURE = 0x4104B4

def operations():
    # (reset before, signed A, signed B, enable mask)
    for i in range(520):
        yield i == 0, 127, 127, 15
    yield False, 127, 12, 15
    yield False, 1, 3, 15
    yield False, 127, 127, 15
    yield True, -128, 127, 15
    yield False, 127, -1, 15
    yield False, 85, 85, 15
    yield False, 0, 0, 0
    for _ in range(10):
        for args in [(127,127,15),(-128,127,15),(85,85,15),(127,-1,15),(0,0,0)]:
            yield (False, *args)
    rng = random.Random(41)
    for i in range(256):
        yield i == 0, rng.randrange(-128,128), rng.randrange(-128,128), i & 15

class Mac:
    """One software client at a time. All lane samples are held until the next step."""
    def __init__(self, io):
        self.io = io
        self.cmd = 0

    def _access(self, lane, page, reset=False):
        select = (lane << 26) | (page << 24)
        self.io.write(0, int(self.cmd | select | (int(reset) << 30)))
        deadline = time.monotonic() + 1
        target = (self.cmd & (1 << 31)) | select | (int(reset) << 30)
        while time.monotonic() < deadline:
            value = int(self.io.read(8))
            if value & 0xCF000000 == target:
                if reset and value & 0x30000000:
                    continue
                return value
        raise TimeoutError(f'MAC status 0x{value:08X}, expected tag 0x{target:08X}')

    def reset(self):
        self.cmd = 0
        self._access(0, 3, True)
        word = self._access(0, 3)
        if word & 0xFFFFFF != SIGNATURE or word & 0x30000000:
            raise RuntimeError(f'Unexpected V4.1 reset response 0x{word:08X}')

    def step(self, a, b, mask=15):
        if not (-128 <= a <= 127 and -128 <= b <= 127 and 0 <= mask < 16):
            raise ValueError('Use signed 8-bit A and B and a 4-bit mask.')
        toggle = (self.cmd ^ 0x80000000) & 0x80000000
        self.cmd = toggle | (mask << 16) | ((b & 255) << 8) | (a & 255)
        result = []
        for lane in range(4):
            main, shadow, diff = [self._access(lane, page) for page in range(3)]
            result.append((main & 0xFFFFFF, shadow & 0xFFFFFF, diff & 0xFFFFFF,
                           (main >> 29) & 1, (main >> 28) & 1))
        return result

def check(mac, out, board_id, bit_hash):
    writer = csv.writer(out)
    writer.writerow(['board_id','bitstream_sha256','phase_deg','frequency_mhz','index',
                     'reset_before','lane','a','b','enable','expected_hex','main_hex',
                     'shadow_hex','xor_hex','valid','flag','pass'])
    errors = count = 0
    for i,(reset,a,b,mask) in enumerate(operations()):
        if reset:
            mac.reset()
            state = [0]*4
        for k,(main,shadow,diff,valid,flag) in enumerate(mac.step(a,b,mask)):
            en = (mask >> k) & 1
            state[k] = (state[k]+a*b*en) & 0xFFFFFF
            ok = valid == 1 and flag == 0 and diff == 0 and main == shadow == state[k]
            writer.writerow([board_id,bit_hash,180,50,i,int(reset),k,a,b,en,
                             *(f'{v:06X}' for v in (state[k],main,shadow,diff)),valid,flag,int(ok)])
            errors += int(not ok)
            count += 1
    print(f'Control checks={count} errors={errors}')
    if errors or count != 3332:
        raise RuntimeError('Inspect the CSV before using this build.')

def load():
    board = os.environ.get('BOARD','')
    if board and board.lower().replace('-','').replace('_','') != 'pynqz2':
        raise RuntimeError('This overlay targets PYNQ-Z2 only.')
    from pynq import Overlay, MMIO
    bit = HERE/'mac_v41.bit'
    overlay = Overlay(str(bit), download=False)
    info = overlay.ip_dict['mac_io']
    if int(info['phys_addr']) != 0x41200000:
        raise RuntimeError('Unexpected AXI address. Check the .hwh file.')
    overlay.download()
    return overlay, Mac(MMIO(0x41200000, 0x10000))

if __name__ == '__main__':
    arg = argparse.ArgumentParser(description='Load the PYNQ-Z2 control overlay and run a board test.')
    arg.add_argument('--program', action='store_true', required=True,
                     help='Replace the currently loaded programmable logic design.')
    arg.add_argument('--board-id', required=True)
    arg.add_argument('--csv', type=Path, required=True)
    args = arg.parse_args()
    if args.csv.exists():
        arg.error('Use a new output path to preserve existing runs.')
    digest = hashlib.sha256((HERE/'mac_v41.bit').read_bytes()).hexdigest()
    overlay, mac = load()
    with args.csv.open('x', newline='') as fp:
        check(mac,fp,args.board_id,digest)
