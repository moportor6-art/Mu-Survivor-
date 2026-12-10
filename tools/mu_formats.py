#!/usr/bin/env python3
"""Lectores de formatos de Mu Online (cliente 0.99b) -> estructuras Python. Solo lectura; los recursos originales NO se suben al repo."""
import struct, math, io
import numpy as np
from PIL import Image
_K = [0xD1,0x73,0x52,0xF6,0xD2,0x9A,0xCB,0x27,0x3E,0xAF,0x59,0x31,0x37,0xB3,0xE7,0xA2]
def file_dec(b):
    w = 0x5E; o = bytearray(len(b))
    for i, c in enumerate(b):
        o[i] = ((c ^ _K[i & 15]) - w) & 0xFF; w = (c + 0x3D) & 0xFF
    return bytes(o)
def euler_matrix(a):
    sr, cr = math.sin(a[0]), math.cos(a[0]); sp, cp = math.sin(a[1]), math.cos(a[1]); sy, cy = math.sin(a[2]), math.cos(a[2])
    return np.array([[cp*cy, sr*sp*cy - cr*sy, cr*sp*cy + sr*sy],
                     [cp*sy, sr*sp*sy + cr*cy, cr*sp*sy - sr*cy],
                     [-sp,   sr*cp,            cr*cp]])
def parse_bmd(path):
    d = open(path, "rb").read()
    if d[:3] != b"BMD": raise ValueError("no BMD")
    if d[3] == 0x0C:
        n = struct.unpack_from("<i", d, 4)[0]; d = file_dec(d[8:8+n])
    elif d[3] == 0x0A: d = d[4:]
    else: raise ValueError("version %d" % d[3])
    p = 32
    nm, nb, na = struct.unpack_from("<HHH", d, p); p += 6
    meshes = []
    for _ in range(nm):
        nv, nn, nt, ntri, tex = struct.unpack_from("<5H", d, p); p += 10
        V = np.frombuffer(d, dtype=np.dtype([("node", "<i2"), ("pad", "<i2"), ("p", "<f4", 3)]), count=nv, offset=p); p += 16 * nv
        N = np.frombuffer(d, dtype=np.dtype([("node", "<i2"), ("pad", "<i2"), ("n", "<f4", 3), ("b", "<i2"), ("pad2", "<i2")]), count=nn, offset=p); p += 20 * nn
        T = np.frombuffer(d, dtype="<f4", count=nt * 2, offset=p).reshape(-1, 2); p += 8 * nt
        tri = np.frombuffer(d, dtype=np.dtype([("poly", "u1"), ("pad", "u1"), ("vi", "<i2", 4), ("ni", "<i2", 4), ("ti", "<i2", 4), ("rest", "u1", 64 - 26)]), count=ntri, offset=p); p += 64 * ntri
        tname = d[p:p+32].split(b"\0")[0].decode("latin1"); p += 32
        meshes.append(dict(V=V, N=N, T=T, tri=tri, tex=tname))
    acts = []
    for _ in range(na):
        k = struct.unpack_from("<H", d, p)[0]; p += 2
        lock = d[p]; p += 1
        if lock: p += 12 * k
        acts.append(k)
    bones = []
    for _ in range(nb):
        dummy = d[p]; p += 1
        if dummy: bones.append(None); continue
        name = d[p:p+32].split(b"\0")[0]; p += 32
        parent = struct.unpack_from("<h", d, p)[0]; p += 2
        pos, rot = [], []
        for k in acts:
            pos.append(np.frombuffer(d, dtype="<f4", count=3 * k, offset=p).reshape(-1, 3)); p += 12 * k
            rot.append(np.frombuffer(d, dtype="<f4", count=3 * k, offset=p).reshape(-1, 3)); p += 12 * k
        bones.append(dict(parent=parent, pos=pos, rot=rot))
    return dict(meshes=meshes, bones=bones, acts=acts, name=d[:32].split(b"\0")[0].decode("latin1"))
def bone_world(bones, act=0, key=0):
    W = []
    for b in bones:
        if b is None: W.append((np.eye(3), np.zeros(3))); continue
        if act < len(b["pos"]) and key < len(b["pos"][act]):
            R = euler_matrix(b["rot"][act][key]); t = b["pos"][act][key].astype(float)
        else: R = np.eye(3); t = np.zeros(3)
        if 0 <= b["parent"] < len(W):
            PR, Pt = W[b["parent"]]; R, t = PR @ R, PR @ t + Pt
        W.append((R, t))
    return W
def mesh_posed(bmd, act=0, key=0, scale=0.01):
    """Devuelve lista de (tex, pos[N,3], nrm[N,3], uv[N,2]) ya en ejes Godot (x, z, -y) y metros."""
    W = bone_world(bmd["bones"], act, key); out = []
    C = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float)
    for m in bmd["meshes"]:
        V, N, T, tri = m["V"], m["N"], m["T"], m["tri"]
        if len(tri) == 0: continue
        P = np.zeros((len(V), 3)); 
        for i, v in enumerate(V):
            nd = int(v["node"]); R, t = W[nd] if 0 <= nd < len(W) else (np.eye(3), np.zeros(3))
            P[i] = R @ v["p"].astype(float) + t
        Nn = np.zeros((len(N), 3))
        for i, n in enumerate(N):
            nd = int(n["node"]); R = W[nd][0] if 0 <= nd < len(W) else np.eye(3)
            Nn[i] = R @ n["n"].astype(float)
        P = (P @ C.T) * scale; Nn = Nn @ C.T
        pos, nrm, uv = [], [], []
        for t_ in tri:
            q = [0, 1, 2] if t_["poly"] == 3 else [0, 1, 2, 0, 2, 3]
            for c in q:
                vi, ni, ti = int(t_["vi"][c]), int(t_["ni"][c]), int(t_["ti"][c])
                if vi >= len(P) or ni >= len(Nn) or ti >= len(T): vi = min(vi, len(P)-1); ni = min(ni, len(Nn)-1); ti = min(ti, len(T)-1)
                pos.append(P[vi]); nrm.append(Nn[ni]); uv.append(T[ti])
        out.append((m["tex"], np.array(pos, np.float32), np.array(nrm, np.float32), np.array(uv, np.float32)))
    return out
def open_tex(path):
    d = open(path, "rb").read(); low = path.lower()
    if low.endswith(".ozj"):
        for off in (24, 0):
            try:
                im = Image.open(io.BytesIO(d[off:])); im.load(); return im.convert("RGB")
            except Exception: pass
        raise ValueError("ozj")
    if low.endswith(".ozt"):
        for off in (4, 0, 8):
            try: return Image.open(io.BytesIO(d[off:])).convert("RGBA")
            except Exception: pass
        raise ValueError("ozt")
    return Image.open(path)
