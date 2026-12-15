#!/usr/bin/env python3
"""Artificial per-gate delay simulation; never labels output as hardware."""
import argparse,csv,pathlib,subprocess
p=argparse.ArgumentParser();p.add_argument('--chips',type=int,default=4)
p.add_argument('--trials',type=int,default=2);p.add_argument('--env',nargs='+',type=int,default=[0,-2,2])
a=p.parse_args()
if a.chips<1 or a.trials<1 or 0 not in a.env or len(set(a.env))!=len(a.env):
    p.error('positive chips/trials; environments must include 0 and be unique')
root=pathlib.Path(__file__).resolve().parents[1];out=root/'results';out.mkdir(exist_ok=True)
fields='board_id architecture build_id condition trial challenge response valid_mask overflow_mask count_a count_b source'.split()
with (out/'SIMULATED_ONLY.csv').open('w',newline='') as f:
    writer=csv.DictWriter(f,fieldnames=fields);writer.writeheader()
    for arch in ('CRO','RO'):
        exe=out/(arch+'_delay.vvp')
        flags=['-DPUF_DELAY_MODEL']+(['-DTEST_RO'] if arch=='RO' else [])
        sources=[root/'rtl'/x for x in ['puf_oscillator.v','puf_bank.v','puf_edge_counter.v','puf_core.v']]
        sources += [root/'sim'/'delay_gate.v',root/'sim'/'tb_sweep.sv']
        subprocess.run(['iverilog','-g2012',*flags,'-s','tb_sweep','-o',str(exe),*map(str,sources)],check=True)
        for chip in range(a.chips):
            for env in a.env:
                for trial in range(a.trials):
                    r=subprocess.run(['vvp',str(exe),f'+CHIP={chip}',f'+ENV={env}',f'+TRIAL={trial}'],
                                     check=True,text=True,capture_output=True)
                    data=[line.split(',')[1:] for line in r.stdout.splitlines() if line.startswith('DATA,')]
                    if len(data)!=256:raise RuntimeError('incomplete simulated challenge set')
                    for ch,e,t,c,response,valid,ov in data:
                        writer.writerow(dict(board_id='sim'+ch,architecture=arch,build_id='delay_model_v1',
                            condition='nominal' if int(e)==0 else 'synthetic_env_'+e,
                            trial=t,challenge=c,response=response,valid_mask=valid,overflow_mask=ov,
                            count_a='',count_b='',source='simulation'))
                    f.flush();print(arch,chip,env,trial,flush=True)
