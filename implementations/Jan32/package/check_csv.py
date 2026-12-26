"""Independent ingest gate. Reject a mismatched build, source, phase or row count."""
import csv, json, hashlib, sys
from pathlib import Path
base=Path(__file__).resolve().parent
if not (base/'freeze.json').exists():
    base=base.parent/'package'
manifest=json.loads((base/'freeze.json').read_text())
def require(cond, message):
    if not cond:
        raise ValueError(message)
def check(directory,source):
    run=json.loads((directory/'run.json').read_text())
    stats=json.loads((directory/'complete.json').read_text())
    require(run['release']==manifest and run['source']==source,'Incorrect build or source')
    require(not (directory/'FAILED.txt').exists(),'Failed run')
    path=directory/'capture.csv'
    require(hashlib.sha256(path.read_bytes()).hexdigest()==stats['csv_sha256'],'CSV changed')
    lanes=manifest['lanes']
    expected=lanes*manifest['repeats']*len(manifest['steps'])
    expected_main=(127*127*521)&0xffffff
    errors=0
    with path.open(newline='') as fp:
        rows=csv.DictReader(fp)
        for i in range(expected):
            r=next(rows)
            idx,lane=divmod(i,lanes)
            p,rep=divmod(idx,manifest['repeats'])
            step=manifest['steps'][p]
            require((r['source'],r['board_id'])==(source,run['board_id']),f'Board/source row {i}')
            require(r['build_hash']==r['bitstream_sha256']==manifest['sha256']['jan.bit'],f'Hash row {i}')
            require([int(r[k]) for k in ['index','lane','instance_id','phase_index','repeat','requested_steps','acknowledged_steps']]==[idx,lane,lane,p,rep,step,step],f'Sequence row {i}')
            require([int(r[k]) for k in ['frequency_mhz','a','b','enable','valid','readout_valid','main_ok','reset_before']]==[50,127,127,1,1,1,1,1],f'Controls row {i}')
            require(abs(float(r['phase_deg'])-(180+step*360/1120))<0.00001,f'Phase row {i}')
            require(abs(float(r['nominal_offset_ps'])-(10000+step*1000/56))<0.001,f'Offset row {i}')
            require(int(r['prior_hex'],16)==127*127*520 and int(r['main_hex'],16)==int(r['expected_hex'],16)==expected_main,f'Arithmetic row {i}')
            xor=int(r['shadow_hex'],16)^expected_main
            require(xor==int(r['xor_hex'],16)==int(r['error_vector_hex'],16) and int(r['flag'])==int(bool(xor)) and int(r['pass'])==int(not xor),f'XOR row {i}')
            require(step!=0 or xor==0,f'Bad control row {i}')
            errors+=int(bool(xor))
        require(next(rows,None) is None,'Extra rows')
    require(expected==stats['rows'] and stats['final_steps']==0 and stats['disagreements']==errors,'Incorrect summary')
    return run['board_id'],expected,errors
if __name__=='__main__':
    if len(sys.argv)<3 or sys.argv[1] not in ('hardware','stub'):
        raise SystemExit('Usage: python3 check_csv.py hardware|stub RUN_DIR [RUN_DIR...]')
    seen=set()
    for folder in sys.argv[2:]:
        board,rows,err=check(Path(folder),sys.argv[1])
        require(board not in seen,'Duplicate board ID')
        seen.add(board)
        print('PASS',sys.argv[1],board,rows,'rows',err,'disagreements')
    print('Distinct board IDs',len(seen))
