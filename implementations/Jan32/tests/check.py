from pathlib import Path
import csv, sys, tempfile
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'package'))
import acquire as ac

N=int(sys.argv[1])
assert ac.EXPECTED == 8403209
meta=dict(lanes=N,sha256={'jan.bit':'stub'},steps=[0,-1,-28,0],repeats=1)
def run(stub,meta=meta):
    with tempfile.TemporaryFile('w+',newline='') as csvfile:
        result=ac.collect(ac.Device(stub,N,False),meta,'SIM_replay','stub',csvfile)
        csvfile.seek(0)
        rows=list(csv.DictReader(csvfile))
        assert len(rows)==result['rows']==N*4
        return rows
with (root/'tests/driver.trace').open('w') as trace:
    data=run(ac.Stub(N,trace))
assert all(d['valid']=='1' and d['main_ok']=='1' and d['xor_hex']=='000000' for d in data)

class Inject(ac.Stub):
    def __init__(self,mode):
        super().__init__(N)
        self.mode=mode
    def write(self,offset,cmd):
        super().write(offset,cmd)
        op=(cmd>>29)&3
        if self.mode=='phase' and op==1: self.word^=1
        if self.mode=='timeout': self.word=self.old
        if self.mode=='fault': self.word|=1<<28
        if op==3:
            if self.mode=='main' and not (cmd&32): self.word^=1
            if self.mode=='invalid': self.word&=~(1<<27)
            if self.mode=='control' and cmd&32: self.word^=1
            if self.mode=='early' and self.pos==-28 and cmd&63==33: self.word^=0x123

raw=run(Inject('early'))
assert [d['error_vector_hex'] for d in raw if d['flag']=='1']==['000123']
for fault in ('main','phase','invalid','control','fault','timeout'):
    try: run(Inject(fault))
    except (RuntimeError,TimeoutError) as err: print('Rejected',fault,str(err))
    else: raise AssertionError(fault)
print('PASS independent command model, XOR retention and six refusal cases')
