#!/usr/bin/env python3
"""Personajes (pose fija de reposo) y monstruos clasicos -> assets/chars. Uso: convert_chars.py <Data> <salida>"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from mu_export import Exporter
D, OUT = sys.argv[1], sys.argv[2]
P = Exporter(D, OUT, "Player"); Mo = Exporter(D, OUT, "Monster")
for n in ("01", "02", "03", "04", "05", "06", "07"):
    files = [f"{k}Class{n}.bmd" for k in ("Helm", "Armor", "Pant", "Glove", "Boot")]
    if all(f.lower() in P.idx for f in files): print("clase", n, P.model("class" + n, files))
mon = ["Spider01","Budge01","Budge_Dragon01","Bull01","Hound01","Lich01","Giant01","Skeleton01","Larva01","Goblin01","Golem01","Dragon01","Kundun01","Balrog01","Yeti01","Worm01"]
for m in mon:
    if m.lower() + ".bmd" in Mo.idx: print(m, Mo.model(m.lower(), [m + ".bmd"]))
import re
n = 0
for k in sorted(Mo.idx):
    if re.fullmatch(r"monster\d+\.bmd", k):
        try:
            if Mo.model(k[:-4], [k]): n += 1
        except Exception as e: print("fallo", k, e)
print(n, "monstruos")
