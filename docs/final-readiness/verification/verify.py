"""Run outside the release. Argument is the root of an extracted Jan32 review package."""
from pathlib import Path
import sys, json, hashlib, csv, os, subprocess, contextlib
root=Path(sys.argv[1]).resolve()
os.chdir(Path(__file__).resolve().parent)
Path('tests').mkdir(exist_ok=True)
sys.path.insert(0,str(root/'package'))
import acquire as ac
meta=ac.load_release()
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
for f,h in meta['rtl_sha256'].items():
    if digest(root/'rtl'/f)!=h:raise RuntimeError(f)
assert meta['steps']==list(range(0,-139,-2))+[0] and meta['repeats']==20 and meta['lanes']==32
with open('tests/driver.trace','w') as trace,open('stub_reference.csv','w',newline='') as sink,open('driver_progress.txt','w') as log,contextlib.redirect_stdout(log):
    dev=ac.Device(ac.Stub(32,trace),32,False)
    stats=ac.collect(dev,meta,'SIM_REPLAY','stub',sink)
assert stats['rows']==45440 and stats['final_steps']==0
lines=Path('tests/driver.trace').read_text().splitlines()
steps=[]; pos=0; caps=[]
for line in lines:
    cmd,status=[int(x,16) for x in line.split()]
    op=(cmd>>29)&3
    if op==1:
        pos+=1 if cmd&1 else -1
        assert (status&4095)==pos%4096
        steps.append(pos)
    if op==2:caps.append(pos)
assert steps==list(range(-1,-139,-1))+list(range(-137,1))
assert caps==[p for p in meta['steps'] for _ in range(20)]
print('Verified frozen RTL, overlay and driver hashes. GPIO words',len(lines),'captures',len(caps),'phase commands',len(steps),flush=True)
tb=(root/'tests/trace_tb.sv').read_text()
def replace(old,new):
    global tb
    assert tb.count(old)==1
    tb=tb.replace(old,new)
replace('integer f,n,i,waits','''integer fd, ack=0, dn=0, up=0, expected_pos=0;
    always @(negedge main_clk) if(resetn && dut.fault!==0) $fatal(1,"Controller fault");
    always @(posedge main_clk) if(psdone) ack=ack+1;
    integer f,n,i,waits''')
replace('f=$fopen','''fd=$fopen("rtl_steps.csv","w");
        $fdisplay(fd,"command,direction,expected_steps,acknowledged_steps,psen_count,psdone_count,locked_stub,controller_fault");
        f=$fopen''')
replace('if(req[30:29]==2) begin','''if(req[30:29]==1) begin
                    if(req[0]) up=up+1; else dn=dn+1;
                    expected_pos=expected_pos+(req[0]?1:-1);
                    if(dut.steps!==expected_pos[11:0] || off!=expected_pos || np!=ack || ack!=dn+up ||
                        !locked || dut.fault || dut.busy) $fatal(1,"step mismatch");
                    $fdisplay(fd,"%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",ack,req[0]?1:-1,expected_pos,$signed(dut.steps),np,ack,locked,dut.fault);
                end
                if(req[30:29]==2) begin
                    if (off != ((caps<1400)?(-2*(caps/20)):0)) $fatal(1,"unexpected capture phase");''')
replace('if (np!=56 || caps!=4 || off!=0 || dut.steps!==0)', '''$fclose(fd);
        $display("PSEN=%0d PSDONE=%0d down=%0d up=%0d end_steps=%0d fault=%0d",np,ack,dn,up,$signed(dut.steps),dut.fault);
        if (np!=276 || ack!=276 || dn!=138 || up!=138 || caps!=1420 || off!=0 || dut.steps!==0 || words!='''+str(len(lines))+')')
replace('initial #500000000','initial #(64\'d50000000000)')
Path('full_tb.sv').write_text(tb)
files=[str(root/'rtl'/name) for name in ['phase_control.sv','acquire_core.sv','mac_puf_top_v4.v','mac_puf_array_v4.v']]
subprocess.run(['iverilog','-g2012','-DLANES=32','-s','trace_tb','-o','test.vvp',*files,'full_tb.sv'],check=True)
with open('rtl_result.txt','w') as log:
    subprocess.run(['vvp','test.vvp'],stdout=log,check=True)
assert [int(r['acknowledged_steps']) for r in csv.DictReader(open('rtl_steps.csv'))]==steps
print(Path('rtl_result.txt').read_text())
