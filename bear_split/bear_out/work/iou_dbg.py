import numpy as np, sys
exec(open('work/step4_6.py').read().split('# IoU видимой зоны')[0].replace("for k, v in FINAL.items():", "for k, v in []:"))
pred_first = np.where(cand.any(0), cand.argmax(0), -1)
for name in ['arm_right', 'arm_left', 'leg_right', 'ear_left', 'hood_rim', 'head_base']:
    i = order.index(name)
    p = (pred_first == i) & inside & (feat_own < 0)
    v = (owner == i) & (feat_own < 0)
    fp = p & ~v; fn = v & ~p
    fo = {order[j]: int((fp & (owner == j)).sum()) for j in range(len(order)) if (fp & (owner == j)).sum() > 300}
    fpred = {order[j] if j >= 0 else 'none': int((fn & (pred_first == j)).sum()) for j in range(-1, len(order)) if (fn & (pred_first == j)).sum() > 300}
    print(name, 'pred', int(p.sum()), 'vis', int(v.sum()), '| pred-but-owned-by', fo, '| owned-but-pred', fpred)
