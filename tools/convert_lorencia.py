#!/usr/bin/env python3
"""Convierte Lorencia (World1) y sus objetos (Object1) a assets para Godot.
Uso: convert_lorencia.py <Data> <salida assets/lorencia>"""
import sys, os, json, struct, math, glob
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import mu_formats as M
D, OUT = sys.argv[1].rstrip("/") + "/", sys.argv[2].rstrip("/") + "/"
os.makedirs(OUT + "mesh", exist_ok=True); os.makedirs(OUT + "tex", exist_ok=True)
# --- indice de archivos sin distinguir mayusculas ---
def index(folder):
    return {f.lower(): f for f in os.listdir(folder)}
IDX = {k: index(D + k) for k in ("Object1", "World1")}
def find_tex(folder, name):
    base, rext = os.path.splitext(name.lower())
    pref = {".jpg": (".ozj", ".jpg"), ".tga": (".ozt", ".tga"), ".png": (".png",)}.get(rext, ())
    for ext in pref + (".ozj", ".ozt", ".jpg", ".tga", ".png"):
        if base + ext in IDX[folder]: return D + folder + "/" + IDX[folder][base + ext]
    return None
tex_done = {}
def export_tex(folder, name):
    base, rext = os.path.splitext(name.lower())
    base = base + ("_t" if rext == ".tga" else "")
    if base in tex_done: return tex_done[base]
    p = find_tex(folder, name); res = None
    if p:
        try:
            im = M.open_tex(p)
            if max(im.size) > 256: im.thumbnail((256, 256))
            alpha = im.mode == "RGBA" and np.array(im)[..., 3].min() < 250
            fn = base + (".png" if alpha else ".jpg")
            if alpha: im.save(OUT + "tex/" + fn)
            else: im.convert("RGB").save(OUT + "tex/" + fn, quality=88)
            res = (fn, alpha)
        except Exception as e: print("tex", name, e)
    tex_done[base] = res; return res
def write_gltf(key, parts):
    """parts: [(texname, pos, nrm, uv)] -> mesh/<key>.gltf + .bin"""
    buf = bytearray(); views = []; accs = []; prims = []; mats = []; images = []; textures = []; mat_ids = {}
    def add(arr, target, typ, ct=5126):
        while len(buf) % 4: buf.append(0)
        off = len(buf); buf.extend(arr.tobytes())
        views.append({"buffer": 0, "byteOffset": off, "byteLength": arr.nbytes, "target": target})
        a = {"bufferView": len(views) - 1, "componentType": ct, "count": len(arr), "type": typ}
        if typ == "VEC3" and target == 34962 and ct == 5126:
            a["min"] = [float(v) for v in arr.min(0)]; a["max"] = [float(v) for v in arr.max(0)]
        accs.append(a); return len(accs) - 1
    for tex, pos, nrm, uv in parts:
        if len(pos) == 0: continue
        t = export_tex("Object1", tex)
        mk = t[0] if t else "_none"
        if mk not in mat_ids:
            m = {"name": mk, "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 1.0}, "doubleSided": True}
            if t:
                images.append({"uri": "../tex/" + t[0]}); textures.append({"source": len(images) - 1})
                m["pbrMetallicRoughness"]["baseColorTexture"] = {"index": len(textures) - 1}
                if t[1]: m["alphaMode"] = "BLEND" if "shadow" in t[0] else "MASK"; m["alphaCutoff"] = 0.5
            mats.append(m); mat_ids[mk] = len(mats) - 1
        uvf = uv.copy()
        prims.append({"attributes": {"POSITION": add(pos, 34962, "VEC3"), "NORMAL": add(nrm, 34962, "VEC3"), "TEXCOORD_0": add(uvf, 34962, "VEC2")}, "material": mat_ids[mk]})
    if not prims: return False
    g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}], "meshes": [{"primitives": prims}],
         "materials": mats, "accessors": accs, "bufferViews": views, "buffers": [{"uri": key + ".bin", "byteLength": len(buf)}]}
    if images: g["images"] = images; g["textures"] = textures
    json.dump(g, open(OUT + "mesh/" + key + ".gltf", "w")); open(OUT + "mesh/" + key + ".bin", "wb").write(buf); return True
# --- tipo de objeto -> archivo (estandar de Mu) ---
RANGES = [(0, 19, "Tree", -1), (20, 29, "Grass", 19), (30, 39, "Stone", 29), (40, 42, "StoneStatue", 39), (43, 43, "SteelStatue", 42), (44, 46, "Tomb", 43),
          (50, 51, "FireLight", 49), (52, 52, "Bonfire", 51), (55, 55, "DoungeonGate", 54), (56, 57, "MerchantAnimal", 55), (58, 58, "TreasureDrum", 57),
          (59, 59, "TreasureChest", 58), (60, 60, "Ship", 59), (65, 67, "SteelWall", 64), (68, 68, "SteelDoor", 67), (69, 74, "StoneWall", 68),
          (75, 78, "StoneMuWall", 74), (80, 80, "Bridge", 79), (81, 84, "Fence", 80), (85, 85, "BridgeStone", 84), (90, 90, "StreetLight", 89),
          (91, 93, "Cannon", 90), (95, 95, "Curtain", 94), (96, 97, "Sign", 95), (98, 101, "Carriage", 97), (102, 103, "Straw", 101), (105, 105, "Waterspout", 104),
          (106, 109, "Well", 105), (110, 110, "Hanging", 109), (111, 111, "Stair", 110), (115, 119, "House", 114), (120, 120, "Tent", 119),
          (121, 126, "HouseWall", 120), (127, 129, "HouseEtc", 126), (130, 132, "Light", 129), (133, 133, "PoseBox", 132), (140, 146, "Furniture", 139),
          (150, 150, "Candle", 149), (151, 153, "Beer", 150)]
def type_name(t):
    for a, b, n, o in RANGES:
        if a <= t <= b: return "%s%02d" % (n, t - o)
    return None
# --- objetos de la ciudad ---
raw = M.file_dec(open(D + "World1/" + IDX["World1"]["encterrain1.obj"], "rb").read())
ver, mapn, cnt = raw[0], raw[1], struct.unpack_from("<h", raw, 2)[0]
objs = []; Cm = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float)
miss = {}; keys = set()
for i in range(cnt):
    t, x, y, z, ax, ay, az, sc = struct.unpack_from("<h3f3ff", raw, 4 + 30 * i)
    n = type_name(t)
    if n is None or (n.lower() + ".bmd") not in IDX["Object1"]: miss[t] = miss.get(t, 0) + 1; continue
    R = M.euler_matrix([math.radians(ax), math.radians(ay), math.radians(az)])
    Rg = Cm @ R @ Cm.T
    objs.append([n, round(x * 0.01, 3), round(z * 0.01, 3), round(-y * 0.01, 3), [round(float(v), 5) for v in Rg.flatten()], round(sc, 3)]); keys.add(n)
print(cnt, "objetos;", len(objs), "colocados; tipos sin modelo:", miss)
ROOFS = set(); ok = 0; FOOT = {}
for k in sorted(keys):
    b = M.parse_bmd(D + "Object1/" + IDX["Object1"][k.lower() + ".bmd"])
    parts = M.mesh_posed(b)
    if k.startswith(("House0", "Tent")) or k == "HouseEtc02":
        allp = np.concatenate([p[1] for p in parts]); hmax = allp[:, 1].max()
        thr = max(2.3, 0.62 * hmax)
        low, high = [], []
        for tex, pos, nrm, uv in parts:
            cy = pos.reshape(-1, 3, 3)[:, :, 1].mean(1)
            r = np.repeat(cy >= thr, 3)
            low.append((tex, pos[~r], nrm[~r], uv[~r])); high.append((tex, pos[r], nrm[r], uv[r]))
        if any(len(p[1]) for p in high):
            write_gltf(k + "_roof", high); ROOFS.add(k); parts = low
    FOOT[k] = parts
    if write_gltf(k, parts): ok += 1
print(ok, "mallas")
# --- colisiones de objetos ---
SOLID = ("Fence", "Well", "Stone", "SteelWall", "SteelStatue", "Tomb", "Treasure", "Carriage", "Cannon", "HouseWall", "HouseEtc01", "HouseEtc03", "Furniture", "Straw", "MerchantAnimal", "Sign", "StreetLight", "Bonfire", "FireLight", "House02", "Beer")
CELL = 0.4
def footprint(k, parts):
    """Lista de rectangulos locales (cx, cz, hx, hz) que cubren la malla a la altura del jugador (0.2-1.5 m)."""
    if k.startswith("Tree"): return [(0.0, 0.0, 0.4, 0.4)]
    if not k.startswith(SOLID): return None
    occ = set()
    for tex, pos, nrm, uv in parts:
        T = pos.reshape(-1, 3, 3)
        for t in T:
            if t[:, 1].min() > 1.5 or t[:, 1].max() < 0.2: continue
            e = max(np.linalg.norm(t[0] - t[1]), np.linalg.norm(t[1] - t[2]), np.linalg.norm(t[2] - t[0]))
            n = max(1, int(math.ceil(e / (CELL * 0.5))))
            for i in range(n + 1):
                for j in range(n + 1 - i):
                    w = np.array([i, j, n - i - j]) / n
                    p = w @ t
                    if 0.2 <= p[1] <= 1.5: occ.add((int(math.floor(p[0] / CELL)), int(math.floor(p[2] / CELL))))
    if not occ: return None
    if k.startswith(("StreetLight", "Sign", "FireLight", "Bonfire")):
        xs = [o[0] for o in occ]; zs = [o[1] for o in occ]
        return [((min(xs) + max(xs) + 1) * CELL / 2, (min(zs) + max(zs) + 1) * CELL / 2, 0.3, 0.3)]
    rects = []; rows = {}
    for x, z in occ: rows.setdefault(z, []).append(x)
    for z, xs in rows.items():
        xs.sort(); s = p = xs[0]
        for x in xs[1:] + [None]:
            if x is not None and x == p + 1: p = x; continue
            rects.append(((s + p + 1) * CELL / 2, (z + 0.5) * CELL, (p - s + 1) * CELL / 2, CELL / 2)); 
            if x is not None: s = p = x
    return rects
FP = {}
for k, parts in FOOT.items():
    FP[k] = footprint(k, parts)
BLK = []
for n, x, y, z, R, sc in objs:
    f = FP.get(n)
    if not f: continue
    ax = np.array([R[0], R[6]]); az = np.array([R[2], R[8]])
    la, lb = np.linalg.norm(ax), np.linalg.norm(az)
    if la < 1e-6 or lb < 1e-6: continue
    ax /= la; az /= lb
    for cx, cz, hx, hz in f:
        wx = x + sc * (R[0] * cx + R[2] * cz); wz = z + sc * (R[6] * cx + R[8] * cz)
        BLK.append([round(wx, 2), round(wz, 2), round(hx * sc, 2), round(hz * sc, 2), round(float(ax[0]), 3), round(float(ax[1]), 3), round(float(az[0]), 3), round(float(az[1]), 3)])
print(len(BLK), "colisiones")
# --- terreno ---
h = open(D + "World1/" + IDX["World1"]["terrainheight.ozb"], "rb").read()
H = np.frombuffer((h[1084:] + bytes(65536))[:65536], np.uint8).reshape(256, 256).astype(np.float32)   # BMP: filas de abajo hacia arriba
m = M.file_dec(open(D + "World1/" + IDX["World1"]["encterrain1.map"], "rb").read())
L1 = np.frombuffer(m[2:2 + 65536], np.uint8).reshape(256, 256); L2 = np.frombuffer(m[2 + 65536:2 + 131072], np.uint8).reshape(256, 256); AL = np.frombuffer(m[2 + 131072:2 + 196608], np.uint8).reshape(256, 256)
att = M.file_dec(open(D + "World1/" + IDX["World1"]["encterrain1.att"], "rb").read())
att = bytes(c ^ (0xFC, 0xCF, 0xAB)[i % 3] for i, c in enumerate(att))
A = np.frombuffer(att[4:4 + 65536 * 2], "<u2" if False else np.uint8)[:65536].reshape(256, 256) if False else np.frombuffer(att[4:4 + 65536], np.uint8).reshape(256, 256)
# --- textura del suelo (16 px por celda) ---
TN = ["TileGrass01", "TileGrass02", "TileGround01", "TileGround02", "TileGround03", "TileWater01", "TileWood01", "TileRock01", "TileRock02"]
CP = 16
tiles = []
for n in TN:
    p = D + "World1/" + IDX["World1"][n.lower() + ".ozj"]
    tiles.append(np.asarray(M.open_tex(p).convert("RGB").resize((CP, CP), Image.LANCZOS), np.float32))
tiles = np.stack(tiles)
# textura de detalle (alta frecuencia, tileable) tomada de los pastos/tierra originales
from PIL import ImageFilter
det = []
for n in ("TileGrass01", "TileGround01", "TileGrass02"):
    im = M.open_tex(D + "World1/" + IDX["World1"][n.lower() + ".ozj"]).convert("L").resize((128, 128), Image.LANCZOS)
    a = np.asarray(im, np.float32); big = np.tile(a, (3, 3)); bl = np.asarray(Image.fromarray(big.astype(np.uint8)).filter(ImageFilter.GaussianBlur(6)), np.float32)[128:256, 128:256]
    det.append(a - bl)
dd = np.mean(det, 0); dd = np.clip(128 + dd * 2.2, 0, 255).astype(np.uint8)
Image.fromarray(dd).save(OUT + "detail.png")
def up(w):   # 256x256 -> 4096x4096 bilineal (centros de celda)
    return np.asarray(Image.fromarray(w.astype(np.float32), "F").resize((256 * CP, 256 * CP), Image.BILINEAR), np.float32)
a2 = np.where(L2 == 255, 0, AL / 255.0).astype(np.float32)
img = np.zeros((256 * CP, 256 * CP, 3), np.float32)
for t in range(len(tiles)):
    w = (L1 == t) * (1 - a2) + ((L2 == t) & (L2 != 255)) * a2
    if not w.any(): continue
    tex = np.tile(tiles[t].astype(np.float32), (256, 256, 1))
    img += tex * up(w)[..., None]
lp = D + "World1/" + IDX["World1"]["terrainlight.ozj"]
LM = np.asarray(M.open_tex(lp).convert("RGB").resize((256 * CP, 256 * CP), Image.BILINEAR), np.float32)
LM = LM[::-1] if os.environ.get("LM_FLIP") else LM
img = np.clip(img * (0.62 + LM / 255.0 * 0.6), 0, 255)
img = img[::-1]   # norte arriba: fila de imagen 0 = y maximo
Image.fromarray(img.astype(np.uint8)).save(OUT + "ground.jpg", quality=85)
(H * 1.5 * 0.01).astype(np.float32).tofile(OUT + "height.f32")
open(OUT + "attr.u8", "wb").write(A.tobytes())
print("tiles usados L1:", sorted(set(L1.flatten().tolist())), "L2:", sorted(set(L2.flatten().tolist()))[:20], "alt", H.min(), H.max())
json.dump({"roofs": sorted(ROOFS), "objects": objs, "size": 256, "cell": 1.0, "hscale": 0.015, "blockers": BLK}, open(OUT + "layout.json", "w"))
