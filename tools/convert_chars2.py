#!/usr/bin/env python3
"""Personajes y monstruos con esqueleto y animaciones -> assets/mu_chars. Uso: convert_chars2.py <Data> <salida> [max_monstruo]"""
import sys, os, re
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
import mu_formats as M
from mu_export import Exporter
from mu_skin import Skinned
D, OUT = sys.argv[1].rstrip("/"), sys.argv[2]
MAXM = int(sys.argv[3]) if len(sys.argv) > 3 else 70
P = Exporter(D, OUT, "Player"); I = Exporter(D, OUT, "Item"); Mo = Exporter(D, OUT, "Monster")
pl = M.parse_bmd(D + "/Player/player.bmd")
ACT = {"idle": (1, 5, True), "walk": (15, 12, True), "atk1": (38, 14), "atk2": (39, 14), "atk3": (40, 14), "cast": (50, 12), "die": (65, 10)}
BK = [(-70,0,-22)]
WOFF = [-55, 0, 0, 0, -35, -45, 0]
WEAP = ["Staff01", "Sword01", "", "Sword02", "Scepter01", "Staff02", ""]
for n in range(1, 8):
    files = [f"{k}Class{n:02d}.bmd" for k in ("Helm", "Armor", "Pant", "Glove", "Boot")]
    if not all(f.lower() in P.idx for f in files): continue
    parts = [M.parse_bmd(D + "/Player/" + P.idx[f.lower()]) for f in files]
    w = (WEAP[n - 1].lower() + ".bmd") if WEAP[n - 1] else ""
    HOFF = (3, 5, WOFF[n - 1]) if WEAP[n - 1].startswith("Staff") else (0, 0, 0)
    att = [(M.parse_bmd(D + "/Item/" + I.idx[w]), I, 33, HOFF, (0, 0, 90)),
           (M.parse_bmd(D + "/Item/" + I.idx[w]), I, 19, (-60, 0, -22), (30, 90, 0))] if w in I.idx else []
    if att and n in (2, 4):   # espadas cruzadas en X sobre la espalda, empuñaduras sobre los hombros
        Wb = M.bone_world(pl["bones"], 1, 0)[19]
        def back(side):   # side=-1 hombro derecho (x-), +1 izquierdo
            d = np.array([-side * 0.55, 0.18, -1.0]); d /= np.linalg.norm(d)
            yy = np.array([0.0, 1.0, 0.0]); yy = yy - d * (yy @ d); yy /= np.linalg.norm(yy)
            xx = np.cross(yy, d); Rt = np.stack([xx, yy, d], 1)
            PS = np.array([side * 9.0, 17.0, 166.0])
            return tuple((Wb[0].T @ (PS - Wb[1])).tolist()), tuple((Wb[0].T @ Rt).flatten().tolist())
        (p1, r1), (p2, r2) = back(-1), back(1)
        att[1] = (att[0][0], I, 19, p1, r1)
        att.append((att[0][0], I, 19, p2, r2))
    elif att:   # baston en diagonal sobre la espalda
        Wb = M.bone_world(pl["bones"], 1, 0)[19]
        d = np.array([0.30, 0.18, 1.0]); d /= np.linalg.norm(d)
        yy = np.array([0.0, 1.0, 0.0]); yy = yy - d * (yy @ d); yy /= np.linalg.norm(yy)
        Rt = np.stack([np.cross(yy, d), yy, d], 1); PP = np.array([-10.0, 17.0, 70.0 - 11.0])
        att[1] = (att[0][0], I, 19, tuple((Wb[0].T @ (PP - Wb[1])).tolist()), tuple((Wb[0].T @ Rt).flatten().tolist()))
    print("clase", n, Skinned(P).build(f"class{n:02d}", pl, parts, ACT, attachments=att))
MA = {"idle": (0, 6, True), "walk": (2, 10, True), "atk1": (3, 12), "atk2": (4, 12), "hit": (5, 10), "die": (6, 8)}
ok = 0
for k in sorted(Mo.idx):
    m = re.fullmatch(r"monster(\d+)\.bmd", k)
    if not m or int(m.group(1)) > MAXM: continue
    try:
        b = M.parse_bmd(D + "/Monster/" + Mo.idx[k])
        if len(b["acts"]) < 7: continue
        if Skinned(Mo).build(k[:-4], b, [b], MA): ok += 1
    except Exception as e: print("fallo", k, e)
print(ok, "monstruos")
