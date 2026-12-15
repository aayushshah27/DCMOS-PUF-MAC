#!/usr/bin/env python3
"""
Compute PUF Uniqueness (inter-die Hamming Distance) and Reliability
(intra-die Hamming Distance) from a simulation dump.

Input lines:  RESP <seed> <temp> <challenge> <resp_hex>
  seed  -> chip id        (one seed = one chip)
  temp  -> 0 nominal, >0 perturbed condition (for reliability)
  resp  -> 8-bit response, two hex digits

Usage: analyze.py <dumpfile> <label>
"""
import sys
from itertools import combinations

NBITS = 8

def popcount(x): return bin(x).count("1")

def load(path):
    # data[(chip,temp)][challenge] = response_int
    data = {}
    with open(path) as f:
        for ln in f:
            p = ln.split()
            if len(p) != 5 or p[0] != "RESP":
                continue
            chip, temp, ch = int(p[1]), int(p[2]), int(p[3])
            resp = int(p[4], 16)
            data.setdefault((chip, temp), {})[ch] = resp
    return data

def uniqueness(data):
    # nominal only
    chips = sorted({c for (c, t) in data if t == 0})
    nominal = {c: data[(c, 0)] for c in chips}
    challenges = sorted(set.intersection(*[set(nominal[c]) for c in chips]))
    per_ch = []
    for ch in challenges:
        vals = [nominal[c][ch] for c in chips]
        pairs = list(combinations(vals, 2))
        if not pairs:
            continue
        avg = sum(popcount(a ^ b) for a, b in pairs) / len(pairs) / NBITS
        per_ch.append(avg)
    U = 100.0 * sum(per_ch) / len(per_ch)
    return U, len(chips), len(challenges)

def reliability(data):
    chips = sorted({c for (c, t) in data if t == 0})
    conds = sorted({t for (c, t) in data if t > 0})
    if not conds:
        return None, 0, 0
    intra = []
    for c in chips:
        if (c, 0) not in data:
            continue
        ref = data[(c, 0)]
        for t in conds:
            if (c, t) not in data:
                continue
            samp = data[(c, t)]
            chs = set(ref) & set(samp)
            for ch in chs:
                intra.append(popcount(ref[ch] ^ samp[ch]) / NBITS)
    avg_intra = sum(intra) / len(intra)
    S = 100.0 * (1.0 - avg_intra)
    return S, len(chips), len(conds)

if __name__ == "__main__":
    path, label = sys.argv[1], sys.argv[2]
    data = load(path)
    U, kc, nch = uniqueness(data)
    S, ks, nc = reliability(data)
    print(f"==== {label} ====")
    print(f"Uniqueness : {U:5.1f}%   (over {kc} chips, {nch} challenges, {kc*(kc-1)//2} pairs)")
    if S is not None:
        print(f"Reliability: {S:5.1f}%   (over {ks} chips, {nc} perturbed conditions)")
    print()
