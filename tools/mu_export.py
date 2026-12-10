import os, json, numpy as np
from PIL import Image
import mu_formats as M
class Exporter:
    def __init__(self, data, out, folder):
        self.D, self.OUT, self.folder = data.rstrip("/") + "/", out.rstrip("/") + "/", folder
        os.makedirs(self.OUT + "mesh", exist_ok=True); os.makedirs(self.OUT + "tex", exist_ok=True)
        self.idx = {f.lower(): f for f in os.listdir(self.D + folder)}; self.done = {}
    def tex(self, name, maxsz=256):
        base, rext = os.path.splitext(name.lower())
        pref = {".jpg": (".ozj", ".jpg"), ".tga": (".ozt", ".tga"), ".png": (".png",)}.get(rext, ())
        ck = base + ("_t" if rext == ".tga" else "")
        if ck in self.done: return self.done[ck]
        res = None
        for ext in pref + (".ozj", ".ozt", ".jpg", ".tga", ".png"):
            if base + ext in self.idx:
                try:
                    im = M.open_tex(self.D + self.folder + "/" + self.idx[base + ext])
                    if max(im.size) > maxsz: im.thumbnail((maxsz, maxsz))
                    alpha = im.mode == "RGBA" and np.array(im)[..., 3].min() < 250
                    fn = ck + (".png" if alpha else ".jpg")
                    (im.save(self.OUT + "tex/" + fn) if alpha else im.convert("RGB").save(self.OUT + "tex/" + fn, quality=88)); res = (fn, alpha)
                except Exception as e: print("tex", name, e)
                break
        self.done[ck] = res; return res
    def gltf(self, key, parts):
        buf = bytearray(); views = []; accs = []; prims = []; mats = []; images = []; textures = []; mid = {}
        def add(arr, typ):
            while len(buf) % 4: buf.append(0)
            off = len(buf); buf.extend(arr.tobytes())
            views.append({"buffer": 0, "byteOffset": off, "byteLength": arr.nbytes, "target": 34962})
            a = {"bufferView": len(views) - 1, "componentType": 5126, "count": len(arr), "type": typ}
            if typ == "VEC3": a["min"] = [float(v) for v in arr.min(0)]; a["max"] = [float(v) for v in arr.max(0)]
            accs.append(a); return len(accs) - 1
        for tex, pos, nrm, uv in parts:
            if len(pos) == 0: continue
            t = self.tex(tex); mk = t[0] if t else "_none"
            if mk not in mid:
                m = {"name": mk, "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 1.0}, "doubleSided": True}
                if t:
                    images.append({"uri": "../tex/" + t[0]}); textures.append({"source": len(images) - 1})
                    m["pbrMetallicRoughness"]["baseColorTexture"] = {"index": len(textures) - 1}
                    if t[1]: m["alphaMode"] = "BLEND" if "shadow" in t[0] else "MASK"; m["alphaCutoff"] = 0.5
                mats.append(m); mid[mk] = len(mats) - 1
            prims.append({"attributes": {"POSITION": add(pos, "VEC3"), "NORMAL": add(nrm, "VEC3"), "TEXCOORD_0": add(uv, "VEC2")}, "material": mid[mk]})
        if not prims: return False
        g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}], "meshes": [{"primitives": prims}], "materials": mats,
             "accessors": accs, "bufferViews": views, "buffers": [{"uri": key + ".bin", "byteLength": len(buf)}]}
        if images: g["images"] = images; g["textures"] = textures
        json.dump(g, open(self.OUT + "mesh/" + key + ".gltf", "w")); open(self.OUT + "mesh/" + key + ".bin", "wb").write(buf); return True
    def model(self, key, files, act=0, key_=0, scale=0.01):
        parts = []
        for f in files:
            p = self.D + self.folder + "/" + self.idx[f.lower()]
            parts += M.mesh_posed(M.parse_bmd(p), act, key_, scale)
        return self.gltf(key, parts)
