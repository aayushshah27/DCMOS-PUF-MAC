"""Assemble local review and collection archives from verified artifacts only."""
from pathlib import Path
import json, hashlib, zipfile
root=Path(__file__).resolve().parent
p=root/'package'
def sha(f): return hashlib.sha256(f.read_bytes()).hexdigest()
def bundle(name,group,entries):
    zpath=root.parent/name
    with zipfile.ZipFile(zpath,'x',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
        for f,arc in entries:
            z.write(f,group+'/'+str(arc).replace('\\','/'))
    with zipfile.ZipFile(zpath) as z:
        assert z.testzip() is None
        assert len(z.namelist())==len(set(z.namelist()))
        print(name,len(z.namelist()),sha(zpath))
    return zpath
meta=json.loads((p/'freeze.json').read_text())
for n,h in meta['sha256'].items():
    assert sha(p/n)==h
assert sha(root/'locked.dcp')==meta['locked_dcp_sha256']
for n,h in meta['rtl_sha256'].items():
    assert sha(root/'rtl'/n)==h
files=[p/n for n in ['jan.bit','jan.hwh','acquire.py','check_csv.py','freeze.json','RUNBOOK.md']]
(p/'SHA256SUMS').write_bytes(''.join(sha(f)+'  '+f.name+'\n' for f in files).encode())
files.append(p/'SHA256SUMS')
images=bundle('Jan32-boards.zip','Jan32',[(f,f.name) for f in files])
runs=sorted((root/'rehearsal'/'stub').glob('*/complete.json'))
assert len(runs)==5
group=[]
for f in runs:
    for n in ['run.json','complete.json','capture.csv']:
        z=f.parent/n
        group.append((z,z.relative_to(root/'rehearsal')))
group.extend([(p/n,Path(n)) for n in ['freeze.json','check_csv.py','RUNBOOK.md']])
stubs=bundle('Jan32-STUB-only.zip','Jan32-STUB',group)
evidence=files+[root/n for n in ['README.md','PROTOCOL.md','locked.dcp','freeze.py','bundle.py','tests/check.py','tests/trace_tb.sv']]
for mask in ('rtl/*','reports/*.rpt','reports/*.txt','reports/*.csv','platform.tcl','rebuild.tcl','review.tcl','image.tcl','boards/pynq-z2/A.0/*.xml'):
    evidence.extend(f for f in root.glob(mask) if f.name!='shared.csv')
review=bundle('Jan32-review.zip','Jan32',[(f,f.relative_to(root)) for f in evidence])
(root.parent/'Jan32-SHA256SUMS.txt').write_bytes(''.join(sha(f)+'  '+f.name+'\n' for f in [images,stubs,review]).encode())
