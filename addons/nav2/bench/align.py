import numpy as np, sys
from scipy import ndimage
from scipy.spatial import cKDTree
def pts(label):
    d = np.load(f'{label}-map.npz'); m = d['data']; r = float(d['res'])
    i, j = np.nonzero(m == 100)
    return np.c_[j * r + float(d['ox']), i * r + float(d['oy'])], r
A, r = pts(sys.argv[1]); B, _ = pts(sys.argv[2])
def frac(P, Q, tol): 
    return float((cKDTree(Q).query(P)[0] <= tol).mean())
print('unaligned: A within 5 cm of B %.3f, B of A %.3f; within 15 cm %.3f %.3f' % (frac(A, B, .05), frac(B, A, .05), frac(A, B, .15), frac(B, A, .15)))
# point-to-point ICP of B onto A (rigid), coarse-to-fine
T = np.eye(3); P = B.copy(); tree = cKDTree(A)
sub = P[::3]
R = np.eye(2); t = np.zeros(2)
for it in range(200):
    Q = sub @ R.T + t
    d, idx = tree.query(Q, distance_upper_bound=1.0)
    ok = np.isfinite(d)
    X, Y = sub[ok], A[idx[ok]]
    mx, my = X.mean(0), Y.mean(0)
    U, _, Vt = np.linalg.svd((X - mx).T @ (Y - my))
    Rn = Vt.T @ U.T
    if np.linalg.det(Rn) < 0: Vt[-1] *= -1; Rn = Vt.T @ U.T
    R, t = Rn, my - Rn @ mx
Pa = B @ R.T + t
ang = np.degrees(np.arctan2(R[1, 0], R[0, 0]))
print('ICP: rotation %.3f deg, translation (%.3f, %.3f) m' % (ang, *t))
print('aligned: A within 5 cm of B %.3f, B of A %.3f; within 15 cm %.3f %.3f' % (frac(A, Pa, .05), frac(Pa, A, .05), frac(A, Pa, .15), frac(Pa, A, .15)))
