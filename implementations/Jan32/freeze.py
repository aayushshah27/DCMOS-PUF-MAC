"""Validate the selected routed 32-lane candidate before publishing local bundles."""
import csv, hashlib, json, re, shutil, sys, xml.etree.ElementTree as ET
from pathlib import Path

root=Path(__file__).resolve().parent
r=root/'reports'
package=root/'package'
lanes=32
def sha(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()
def read(name):
    return (r/(name+'.rpt')).read_text(errors='replace')
def require(value,label):
    if not value:
        raise RuntimeError('Release gate: '+label)
def match(text,pattern):
    m=re.search(pattern,text,re.M)
    require(m,pattern)
    return m.group(1)
def slack(name):
    return float(match(read(name),r'^Slack \(MET\)\s*:\s+([-0-9.]+)ns'))
summary=read('timing')
require('All user specified timing constraints are met' in summary,'initial phase timing')
require(not re.search(r'^ There are [1-9]',summary,re.M),'check timing')
metrics=match(summary,r'^\s*([0-9.]+\s+[0-9.]+\s+0\s+\d+\s+[0-9.]+\s+[0-9.]+\s+0\s+\d+[^\n]*)$').split()
require(float(metrics[0])>=0 and float(metrics[4])>=0,'slack')
require('Checks found: 0' in read('bit_drc'),'bitstream DRC')
require(match(read('route'),r'fully routed nets.+?:\s*(\d+)')==match(read('route'),r'routable nets.+?:\s*(\d+)'),'routing')
require(re.search(r'nets with routing errors.+?:\s*0\b',read('route')),'routing errors')
require(re.search(r'^\| DSPs\s*\|\s*0\s*\|',read('utilization'),re.M),'DSP count')
props=read('mmcm')
for name,value in [('CLKOUT0_USE_FINE_PS','0'),('CLKOUT1_USE_FINE_PS','1'),('CLKFBOUT_USE_FINE_PS','0'),('CLKOUT1_PHASE','180')]:
    require(float(match(props,'^'+name+r'\s+\S+\s+\S+\s+(\S+)'))==float(value),name)
clocks=read('clocks')
for pattern in (r'20.000\s+\{0.000 10.000\}[^\n]+mmcm/CLKOUT0',r'20.000\s+\{10.000 20.000\}[^\n]+mmcm/CLKOUT1'):
    require(re.search(pattern,clocks),pattern)
pairs=list(csv.DictReader((r/'pairs.csv').open()))
require(len(pairs)==lanes*24 and len(set(d['main_d'] for d in pairs))==len(pairs),'unique data nets')
require({(int(d['lane']),int(d['bit'])) for d in pairs}=={(i,j) for i in range(lanes) for j in range(24)},'pair coverage')
require(all(d['main_d'] and d['main_d']==d['shadow_d'] and d['same']=='1' for d in pairs),'net sharing')
require('PASS GPIO replay lanes='+str(lanes) in (r/'replay.txt').read_text(),'protocol')
hwh=root/'design/jan.gen/sources_1/bd/system/hw_handoff/system.hwh'
tree=ET.parse(hwh)
modules={m.get('INSTANCE'):m for m in tree.iter('MODULE')}
require(any(m.get('INSTANCE')=='mac_io' and int(m.get('BASEVALUE'),16)==0x41200000 for m in tree.iter('MEMRANGE')),'AXI map')
for mod,params in [('ps7',{'PCW_ACT_FPGA0_PERIPHERAL_FREQMHZ':100,'PCW_M_AXI_GP0_FREQMHZ':50}),('mac_io',{'C_ALL_OUTPUTS':1,'C_ALL_INPUTS_2':1,'C_GPIO_WIDTH':32,'C_GPIO2_WIDTH':32}),('reset_ctrl',{'C_EXT_RESET_HIGH':0})]:
    for key,value in params.items():
        require(any(e.get('NAME')==key and float(e.get('VALUE'))==value for e in modules[mod].iter('PARAMETER')),key)
# Shortening the delay reduces main->shadow setup (excluding target arithmetic)
# and shadow->main hold. This first-order bound is a guard, not a timing signoff.
sensitive=min(slack('control_max'),slack('return_min'))
stop=min(224,int((sensitive-0.5)*56)//2*2)
require(stop>=2,'control path headroom')
schedule=list(range(0,-stop-1,-2))+[0]
print('PASS preflight',len(pairs),'pairs, WNS',metrics[0],'WHS',metrics[4],'guard slack',sensitive,'limit',stop,'steps')
if sys.argv[1:]!=['--freeze']:
    sys.exit(0)
require(not (package/'freeze.json').exists(),'already frozen')
locked=root/'locked.dcp'
require(locked.stat().st_size>100000,'locked implementation')
bit=root/'pynq_mac.bit'
data=bit.read_bytes()
require(len(data)>3000000 and b'pynq_mac' in data[:256] and b'7z020clg400' in data[:256] and bytes.fromhex('AA995566') in data[:1024],'image format')
require('Bitgen Completed Successfully' in (root/'review.log').read_text(errors='replace'),'write_bitstream log')
shutil.copyfile(bit,package/'jan.bit')
shutil.copyfile(hwh,package/'jan.hwh')
manifest=dict(target='PYNQ-Z2',tool='Vivado 2026.1',lanes=lanes,operands=[127,127],warmup=520,
              frequency_mhz=50,initial_phase_deg=180,steps=schedule,repeats=20,guard_ns=0.5,
              sha256={name:sha(package/name) for name in ['jan.bit','jan.hwh','acquire.py','check_csv.py']},
              locked_dcp_sha256=sha(locked),baseline='4dd9468',controller='18e4977',
              rtl_sha256={p.name:sha(p) for p in sorted((root/'rtl').glob('*.*'))})
(package/'freeze.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('Image',manifest['sha256']['jan.bit'],'rows per board',len(schedule)*lanes*20)
