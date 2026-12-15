#!/usr/bin/env python3
"""Matched-challenge HD metrics. Baseline is trial 0 at named reference condition.
Reports raw metrics over all responses. No silent unstable-bit filtering.
Never treats repeat runs or placement variants as different physical chips.
"""
import argparse, csv, itertools, json, statistics
from collections import defaultdict

def analyze(rows, bits=8, reference='nominal'):
    if bits < 1 or bits > 8:
        raise ValueError('bits must be 1..8')
    groups=defaultdict(list)
    seen=set()
    for r in rows:
        key=tuple(r[x] for x in ('board_id','architecture','build_id','condition','trial','challenge'))
        if key in seen: raise ValueError(f'duplicate measurement: {key}')
        seen.add(key)
        for name in ('trial','challenge','response','valid_mask','overflow_mask'):
            r[name]=int(r[name])
        if not 0 <= r['challenge'] <= 255: raise ValueError('challenge out of range')
        if any(not 0 <= r[name] < (1<<bits) for name in ('response','valid_mask','overflow_mask')):
            raise ValueError('response/mask outside configured width')
        groups[(r['architecture'],r['build_id'],r['source'])].append(r)
    output=[]
    for (arch,build,source),rr in sorted(groups.items()):
        base={}
        for r in rr:
            if r['condition']==reference and r['trial']==0:
                base[(r['board_id'],r['challenge'])]=r['response']
        distances=[]; missing=0
        per_condition=defaultdict(list)
        for r in rr:
            if r['condition']==reference and r['trial']==0: continue
            key=(r['board_id'],r['challenge'])
            if key not in base: missing+=1; continue
            d=(r['response'] ^ base[key]).bit_count()/bits
            distances.append(d); per_condition[r['condition']].append(d)
        boards=sorted({r['board_id'] for r in rr})
        pairs=[]
        for a,b in itertools.combinations(boards,2):
            matched=[(base[(a,c)] ^ base[(b,c)]).bit_count()/bits
                     for c in range(256) if (a,c) in base and (b,c) in base]
            if matched: pairs.append({'boards':[a,b],'matched_challenges':len(matched),
                                      'hd_percent':100*statistics.mean(matched)})
        # Average each chip-pair equally.
        uniq=statistics.mean(p['hd_percent'] for p in pairs) if pairs else None
        output.append(dict(architecture=arch,build_id=build,source=source,
            boards=len(boards),samples=len(rr),baseline_samples=len(base),
            full_mask_samples=sum(r['valid_mask']==(1<<bits)-1 for r in rr),
            overflow_samples=sum(r['overflow_mask']!=0 for r in rr),
            reliability_percent=100*(1-statistics.mean(distances)) if distances else None,
            reliability_by_condition={k:100*(1-statistics.mean(v)) for k,v in per_condition.items()},
            matched_repeats=len(distances),repeats_missing_baseline=missing,
            uniqueness_percent=uniq,matched_board_pairs=pairs,
            uniformity_percent=100*sum(r['response'].bit_count() for r in rr)/(bits*len(rr)),
            note=('Hardware inter-device uniqueness requires different physical boards, same bitstream. '
                  'Simulation labels denote artificial devices only. Invalid bits remain in raw metrics; '
                  'report valid coverage separately. Inspect missing/mismatched challenge coverage.')))
    return output

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('csv',nargs='+');p.add_argument('--bits',type=int,default=8)
    p.add_argument('--reference',default='nominal');p.add_argument('--output')
    args=p.parse_args();rows=[]
    for path in args.csv:
        with open(path,newline='') as f: rows.extend(csv.DictReader(f))
    text=json.dumps(analyze(rows,args.bits,args.reference),indent=2)
    print(text)
    if args.output:
        with open(args.output,'w') as f: f.write(text+'\n')
