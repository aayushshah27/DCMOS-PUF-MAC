"""Generate an expected command/response trace for driver_tb.sv. No board access."""
import io
from mac_v41 import Mac, check
class Model:
    def __init__(self,fd):
        self.fd=fd
        self.acc=[0]*4
        self.seq=0
        self.valid=0
    def write(self,off,w):
        assert off==0
        self.w=w
        seq=(w>>31)&1
        if w>>30 & 1:
            self.acc=[0]*4
            self.valid=0
            self.seq=0
        elif seq!=self.seq:
            self.seq=seq
            self.valid=1
            a,b=[int.from_bytes(bytes([(w>>i)&255]),'little',signed=True) for i in (0,8)]
            for k in range(4):
                if w>>(16+k)&1:self.acc[k]=(self.acc[k]+a*b)%16777216
    def read(self,off):
        assert off==8
        lane=(self.w>>26)&3
        page=(self.w>>24)&3
        data=[self.acc[lane],self.acc[lane],0,0x4104B4][page]
        out=(self.w&0xCF000000)|(self.valid<<29)|data
        self.fd.write(f'{self.w:08x} {out:08x}\n')
        return out
with open('driver.trace','w') as f:
    check(Mac(Model(f)),io.StringIO(),'simulation','none')
