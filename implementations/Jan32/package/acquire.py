"""January fixed challenge. Hardware access requires --program. No PYNQ import in dry runs."""
import argparse
import csv
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import time

HERE = Path(__file__).resolve().parent
ADDR = 0x41200000
MASK = (1 << 24) - 1
A, B, WARM = 127, 127, 520
PRIOR = (A * B * WARM) & MASK
EXPECTED = (PRIOR + A * B) & MASK
FIELDS = ("board_id bitstream_sha256 phase_deg frequency_mhz index reset_before lane a b enable "
          "expected_hex main_hex shadow_hex xor_hex valid flag pass source build_hash instance_id "
          "repeat phase_index requested_steps acknowledged_steps nominal_offset_ps "
          "prior_hex main_ok readout_valid error_vector_hex phase_basis").split()

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def load_release():
    meta = json.loads((HERE / 'freeze.json').read_text())
    for name in ('jan.bit','jan.hwh','acquire.py'):
        if digest(HERE / name) != meta['sha256'][name]:
            raise RuntimeError('Frozen file mismatch: ' + name)
    if meta['lanes'] not in (16,32) or meta['operands'] != [A,B] or meta['warmup'] != WARM:
        raise RuntimeError('Release configuration mismatch')
    schedule = meta['steps']
    if (schedule[0] != 0 or schedule[-1] != 0 or min(schedule) >= 0 or
        any(type(n) is not int or not -224 <= n <= 0 for n in schedule) or meta['repeats'] < 2):
        raise RuntimeError('Invalid phase schedule')
    return meta

def hardware():
    if os.environ.get("BOARD","").lower().replace("-","").replace("_","") not in ("","pynqz2"):
        raise RuntimeError("Use this image only on a TUL PYNQ-Z2")
    from pynq import Overlay, MMIO
    overlay = Overlay(str(HERE / 'jan.bit'), download=False)
    info = overlay.ip_dict['mac_io']
    if int(info['phys_addr']) != ADDR or int(info['addr_range']) < 16:
        raise RuntimeError('Unexpected AXI map')
    overlay.download()
    return MMIO(ADDR,16), overlay

class Stub:
    """Independent command model. No assumed device entropy or synthetic board statistics."""
    def __init__(self, lanes, trace=None):
        self.lanes, self.trace = lanes, trace
        self.word = self.old = self.pos = 0
        self.stale = self.valid = False
        self.sample = 0

    def write(self, offset, cmd):
        if offset != 0 or not (cmd ^ self.word) & 0x80000000:
            raise RuntimeError('Unexpected command toggle')
        op = (cmd >> 29) & 3
        ok = True
        if op == 0:
            data = (self.pos & 0xfff) if cmd & 1 else (0x4A3200 | self.lanes)
        elif op == 1:
            nxt = self.pos + (1 if cmd & 1 else -1)
            self.valid = False
            ok = -224 <= nxt <= 0
            if ok:
                self.pos = nxt
            data = (self.pos & 0xfff) if ok else 0
        elif op == 2:
            a, b = [(v & 127) - (v & 128) for v in (cmd,cmd >> 8)]
            self.sample = (521*a*b) & MASK
            self.valid = True
            data = self.pos & 0xfff
        else:
            ok = self.valid and (cmd & 31) < self.lanes
            data = self.sample
        self.old, self.stale = self.word, True
        self.word = (cmd & 0xe0000000) | (int(ok)<<27) | data
        if self.trace:
            self.trace.write(f'{cmd:08x} {self.word:08x}\n')

    def read(self, offset):
        if offset != 8:
            raise RuntimeError('Unexpected GPIO read address')
        if self.stale:
            self.stale = False
            return self.old
        return self.word

class Device:
    def __init__(self, io, lanes, real):
        self.io, self.lanes, self.real = io, lanes, real
        self.seq = int(io.read(8)) & 0x80000000
        self.pos = None
        if self.send(0)[0] != (0x4A3200 | lanes):
            raise RuntimeError('Unexpected build signature or lane count')
        self.pos = self.position()
        if self.pos != 0:
            raise RuntimeError('Start from a freshly programmed image')

    def send(self, op, payload=0):
        self.seq ^= 0x80000000
        tag = self.seq | op << 29
        self.io.write(0, int(tag | payload))
        deadline = time.monotonic()+1
        while time.monotonic() < deadline:
            w = int(self.io.read(8))
            if (w & 0xe0000000) != tag:
                continue
            if w & (1<<28):
                raise RuntimeError('MMCM fault. Reprogram the frozen overlay')
            valid = (w >> 27) & 1
            if op != 3 and not valid:
                raise RuntimeError('Command rejected')
            return w & MASK, valid
        raise TimeoutError(f'GPIO timeout op={op} tag=0x{tag:08x}')

    def position(self):
        value = self.send(0,1)[0]
        return (value & 2047) - (value & 2048)

    def move(self, target):
        if not -224 <= target <= 0:
            raise ValueError('Phase outside lab limits')
        while self.pos != target:
            direction = int(target > self.pos)
            nxt = self.pos + (1 if direction else -1)
            if self.send(1,direction)[0] != (nxt & 4095):
                raise RuntimeError('Unexpected PSDONE counter')
            self.pos = nxt
        if self.real:
            time.sleep(0.001)
        if self.position() != target:
            raise RuntimeError('Phase readback changed')

    def capture(self):
        if self.send(2,(B<<8) | A)[0] != (self.pos & 4095):
            raise RuntimeError('Phase changed at launch')
        words = []
        for lane in range(self.lanes):
            main,v = self.send(3,lane)
            early,u = self.send(3,32|lane)
            words.append((main,early,v & u))
        if self.position() != self.pos:
            raise RuntimeError('Phase changed during readout')
        return words

def collect(dev, meta, board, source, fp):
    out = csv.writer(fp)
    out.writerow(FIELDS)
    h = meta['sha256']['jan.bit']
    index = differences = 0
    for p,target in enumerate(meta['steps']):
        dev.move(target)
        pos = dev.pos
        for repeat in range(meta['repeats']):
            failed = False
            for lane,(main,early,valid) in enumerate(dev.capture()):
                xor = main ^ early
                main_ok = int(main == EXPECTED)
                usable = int(main_ok and valid)
                differences += int(xor != 0)
                out.writerow([board,h,f'{(560+pos)*360/1120:.6f}',50,index,1,lane,A,B,1,
                              f'{EXPECTED:06X}',f'{main:06X}',f'{early:06X}',f'{xor:06X}',
                              valid,int(bool(xor)),int(usable and not xor),source,h,lane,repeat,p,
                              target,pos,f'{10000+pos*1000/56:.3f}',f'{PRIOR:06X}',main_ok,valid,
                              f'{xor:06X}','acknowledged_nominal'])
                failed |= not usable or (pos == 0 and xor != 0)
            fp.flush()
            if failed:
                raise RuntimeError('Invalid readout, main arithmetic error or disagreement at control phase')
            index += 1
        os.fsync(fp.fileno())
        print(f'phase {p+1}/{len(meta["steps"])} steps={pos} rows={index*dev.lanes}',flush=True)
    return dict(rows=index*dev.lanes,disagreements=differences,final_steps=dev.position())

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--program',action='store_true',help='Reconfigure a PYNQ-Z2 and collect measurements')
    mode.add_argument('--dry-run',action='store_true',help='Use simulated GPIO only')
    parser.add_argument('--board-id',required=True)
    parser.add_argument('--out',type=Path,default=Path('runs'))
    args = parser.parse_args()
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_-]{0,31}',args.board_id):
        parser.error('Use a simple board ID, e.g. Z2-01')
    meta = load_release()
    source = 'hardware' if args.program else 'stub'
    board = args.board_id if args.program else 'SIM_'+args.board_id
    stamp = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S_%fZ')
    run = args.out/source/(board+'_'+stamp)
    run.mkdir(parents=True,exist_ok=False)
    record = dict(source=source,board_id=board,start_utc=stamp,release=meta)
    (run/'run.json').write_text(json.dumps(record,indent=2))
    try:
        if args.program:
            io,overlay = hardware()
        else:
            io = Stub(meta['lanes'])
        dev = Device(io,meta['lanes'],args.program)
        partial = run/'capture.partial'
        with partial.open('x',newline='') as fp:
            stats = collect(dev,meta,board,source,fp)
        if stats['final_steps'] != 0 or stats['rows'] != meta['lanes']*meta['repeats']*len(meta['steps']):
            raise RuntimeError('Incomplete run')
        stats['csv_sha256'] = digest(partial)
        partial.rename(run/'capture.csv')
        (run/'complete.json').write_text(json.dumps(stats,indent=2))
        print('COMPLETE',source,run,stats)
    except BaseException as exc:
        (run/'FAILED.txt').write_text(repr(exc))
        print('STOPPED. Keep the failed run separate. Reprogram on the next attempt.', file=sys.stderr)
        raise

if __name__=='__main__':
    main()
