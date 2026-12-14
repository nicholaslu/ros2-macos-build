import re, glob, numpy as np, itertools, statistics as st  # run in a directory with acc*.log eig*.log and *-map.npz
def reports(path):
    txt = open(path, errors='replace').read()
    out = []
    for blk in txt.split('Solver Summary')[1:]:
        g = lambda pat: float(re.search(pat, blk).group(1))
        out.append(dict(total=g(r'\nTotal\s+([0-9.e+-]+)'), lin=g(r'Linear solver\s+([0-9.e+-]+) \('),
                        final=g(r'Final\s+([0-9.e+-]+)'), init=g(r'Initial\s+([0-9.e+-]+)'),
                        pb=int(re.search(r'Parameter blocks\s+(\d+)', blk).group(1)),
                        its=int(re.search(r'Minimizer iterations\s+(\d+)', blk).group(1)),
                        lib=(re.search(r'Sparse linear algebra library (\S+)', blk) or [0,'-'])[1]))
    return out
def occ(label):
    d = np.load(f'{label}-map.npz'); m = d['data']; return m, float(d['res']), float(d['ox']), float(d['oy'])
def to_canvas(m, res, ox, oy, X0, Y0, W, H):
    c = np.full((H, W), -1, np.int8); i = int(round((oy - Y0) / res)); j = int(round((ox - X0) / res))
    c[i:i + m.shape[0], j:j + m.shape[1]] = m; return c
def compare(a, b):
    A, B = occ(a), occ(b)
    res = A[1]; X0 = min(A[2], B[2]); Y0 = min(A[3], B[3])
    X1 = max(A[2] + A[0].shape[1] * res, B[2] + B[0].shape[1] * res); Y1 = max(A[3] + A[0].shape[0] * res, B[3] + B[0].shape[0] * res)
    W, H = int(round((X1 - X0) / res)) + 1, int(round((Y1 - Y0) / res)) + 1
    ca, cb = to_canvas(*A, X0, Y0, W, H), to_canvas(*B, X0, Y0, W, H)
    oa, ob = ca == 100, cb == 100
    # occupied cells within 1 cell (5 cm) of the other map's: tolerance for sub-cell shifts
    def dil(x): 
        y = x.copy(); y[1:] |= x[:-1]; y[:-1] |= x[1:]; y[:, 1:] |= x[:, :-1]; y[:, :-1] |= x[:, 1:]; return y
    inter = (oa & dil(ob)).sum(); 
    return dict(occ_a=int(oa.sum()), occ_b=int(ob.sum()), exact_iou=round((oa & ob).sum() / max(1, (oa | ob).sum()), 4),
                match_a_in_b=round(inter / max(1, oa.sum()), 4), match_b_in_a=round((ob & dil(oa)).sum() / max(1, ob.sum()), 4),
                known_disagree=round(((ca != -1) & (cb != -1) & ((ca == 100) != (cb == 100))).sum() / max(1, ((ca != -1) & (cb != -1)).sum()), 5))
for kind in ('acc', 'eig'):
    for f in sorted(glob.glob(f'{kind}?.log')):
        r = reports(f)
        if not r: print(f, 'no reports'); continue
        tot = [x['total'] for x in r]
        print(f"{f}: {len(r)} loop-closure solves, lib {r[0]['lib']}, total {sum(tot)*1000:.1f} ms, mean {st.mean(tot)*1000:.2f} ms, "
              f"median {st.median(tot)*1000:.2f} ms, max {max(tot)*1000:.2f} ms (blocks {max(x['pb'] for x in r)}), "
              f"iterations {sum(x['its'] for x in r)}, final cost last {r[-1]['final']:.4g}, sum final {sum(x['final'] for x in r):.4g}")
labels = sorted(f[:-8] for f in glob.glob('*-map.npz') if f[:3] in ('acc', 'eig'))
for a, b in itertools.combinations(labels, 2):
    print(a, b, compare(a, b))
