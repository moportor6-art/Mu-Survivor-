"""Exporta modelos de Mu con esqueleto y animaciones a glTF (skin rigido: cada vertice a un hueso)."""
import json, os, math
import numpy as np
import mu_formats as M
C = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float)
def mat2quat(R):
    t = R[0, 0] + R[1, 1] + R[2, 2]
    if t > 0:
        s = math.sqrt(t + 1) * 2; q = [(R[2, 1] - R[1, 2]) / s, (R[0, 2] - R[2, 0]) / s, (R[1, 0] - R[0, 1]) / s, 0.25 * s]
    elif R[0, 0] > R[1, 1] and R[0, 0] > R[2, 2]:
        s = math.sqrt(1 + R[0, 0] - R[1, 1] - R[2, 2]) * 2; q = [0.25 * s, (R[0, 1] + R[1, 0]) / s, (R[0, 2] + R[2, 0]) / s, (R[2, 1] - R[1, 2]) / s]
    elif R[1, 1] > R[2, 2]:
        s = math.sqrt(1 + R[1, 1] - R[0, 0] - R[2, 2]) * 2; q = [(R[0, 1] + R[1, 0]) / s, 0.25 * s, (R[1, 2] + R[2, 1]) / s, (R[0, 2] - R[2, 0]) / s]
    else:
        s = math.sqrt(1 + R[2, 2] - R[0, 0] - R[1, 1]) * 2; q = [(R[0, 2] + R[2, 0]) / s, (R[1, 2] + R[2, 1]) / s, 0.25 * s, (R[1, 0] - R[0, 1]) / s]
    q = np.array(q); return q / np.linalg.norm(q)
def bone_local(b, act, key, scale):
    if b is None or act >= len(b["pos"]) or key >= len(b["pos"][act]): return np.zeros(3), np.array([0, 0, 0, 1.0])
    R = M.euler_matrix(b["rot"][act][key]); t = b["pos"][act][key].astype(float)
    if b.get("parent", 0) < 0:   # hueso raiz: sin desplazamiento horizontal (LockPositions de Mu)
        t = t.copy(); t[0] = b["pos"][act][0][0]; t[1] = b["pos"][act][0][1]
    return (C @ t) * scale, mat2quat(C @ R @ C.T)
class Skinned:
    def __init__(self, exporter): self.ex = exporter
    def build(self, key, skel, mesh_parts, actions, scale=0.01, attachments=()):
        """skel: bmd con huesos y acciones; mesh_parts: lista de bmd con mallas; actions: {nombre: (indice, fps)}.
        attachments: [(bmd, joint_index, offset_pos(3), euler_deg(3))] mallas pegadas a un hueso (armas)."""
        ex = self.ex; bones = skel["bones"]; nb = len(bones)
        buf = bytearray(); views = []; accs = []
        def add(arr, typ, ct=5126, target=None, minmax=False):
            while len(buf) % 4: buf.append(0)
            off = len(buf); buf.extend(arr.tobytes())
            v = {"buffer": 0, "byteOffset": off, "byteLength": arr.nbytes}
            if target: v["target"] = target
            views.append(v)
            a = {"bufferView": len(views) - 1, "componentType": ct, "count": len(arr), "type": typ}
            if minmax: a["min"] = [float(x) for x in arr.min(0)]; a["max"] = [float(x) for x in arr.max(0)]
            accs.append(a); return len(accs) - 1
        # nodos: 0 = raiz de escena, 1..nb = huesos, luego mallas
        nodes = [{"name": "Armature", "children": []}]
        rest_act = list(actions.values())[0][0]
        for i, b in enumerate(bones):
            t, q = bone_local(b, rest_act, 0, scale)
            nodes.append({"name": "b%d" % i, "translation": [float(x) for x in t], "rotation": [float(x) for x in q]})
        for i, b in enumerate(bones):
            p = b["parent"] if b else -1
            (nodes[0]["children"] if not (0 <= p < nb) else nodes[1 + p].setdefault("children", [])).append(1 + i)
        # animaciones
        anims = []
        for name, spec in actions.items():
            act, fps = spec[0], spec[1]; loop = len(spec) > 2 and spec[2]
            nk = skel["acts"][act] if act < len(skel["acts"]) else 1
            nt = nk + (1 if loop and nk > 1 else 0)   # cierra el ciclo: ultimo fotograma = primero
            times = np.arange(nt, dtype=np.float32) / float(fps)
            ti = add(times, "SCALAR"); ch = []; sm = []
            for i, b in enumerate(bones):
                tr = []; rt = []
                for k in range(nt):
                    t, q = bone_local(b, act, k % nk, scale); tr.append(t); rt.append(q)
                sm.append({"input": ti, "output": add(np.array(tr, np.float32), "VEC3"), "interpolation": "LINEAR"}); ch.append({"sampler": len(sm) - 1, "target": {"node": 1 + i, "path": "translation"}})
                sm.append({"input": ti, "output": add(np.array(rt, np.float32), "VEC4"), "interpolation": "LINEAR"}); ch.append({"sampler": len(sm) - 1, "target": {"node": 1 + i, "path": "rotation"}})
            anims.append({"name": name, "samplers": sm, "channels": ch})
        # malla con skin
        prims = []; mats = []; images = []; textures = []; mid = {}
        for bmd in mesh_parts:
            for m in bmd["meshes"]:
                tri = m["tri"]
                if len(tri) == 0: continue
                V, N, T = m["V"], m["N"], m["T"]
                pos, nrm, uv, jn = [], [], [], []
                for t_ in tri:
                    q = [0, 1, 2] if t_["poly"] == 3 else [0, 1, 2, 0, 2, 3]
                    for c in q:
                        vi = min(int(t_["vi"][c]), len(V) - 1); ni = min(int(t_["ni"][c]), len(N) - 1); ti_ = min(int(t_["ti"][c]), len(T) - 1)
                        pos.append((C @ V[vi]["p"].astype(float)) * scale); nrm.append(C @ N[ni]["n"].astype(float)); uv.append(T[ti_]); nd = int(V[vi]["node"]); jn.append(nd if 0 <= nd < nb else 0)
                tex = ex.tex(m["tex"]); mk = tex[0] if tex else "_none"
                if mk not in mid:
                    mt = {"name": mk, "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 1.0}, "doubleSided": True}
                    if tex:
                        images.append({"uri": "../tex/" + tex[0]}); textures.append({"source": len(images) - 1}); mt["pbrMetallicRoughness"]["baseColorTexture"] = {"index": len(textures) - 1}
                        if tex[1]: mt["alphaMode"] = "MASK"; mt["alphaCutoff"] = 0.5
                    mats.append(mt); mid[mk] = len(mats) - 1
                n = len(pos); J = np.zeros((n, 4), np.uint8); J[:, 0] = jn; W = np.zeros((n, 4), np.float32); W[:, 0] = 1
                prims.append({"attributes": {"POSITION": add(np.array(pos, np.float32), "VEC3", target=34962, minmax=True), "NORMAL": add(np.array(nrm, np.float32), "VEC3", target=34962),
                              "TEXCOORD_0": add(np.array(uv, np.float32), "VEC2", target=34962), "JOINTS_0": add(J, "VEC4", ct=5121, target=34962), "WEIGHTS_0": add(W, "VEC4", target=34962)}, "material": mid[mk]})
        meshes_out = [{"primitives": prims}] if prims else []
        att_nodes = []
        for (abmd, aex, joint, apos, aeul) in attachments:
            ap = []
            for m in abmd["meshes"]:
                tri = m["tri"]
                if len(tri) == 0: continue
                V, N, T = m["V"], m["N"], m["T"]; pos, nrm, uv = [], [], []
                for t_ in tri:
                    q = [0, 1, 2] if t_["poly"] == 3 else [0, 1, 2, 0, 2, 3]
                    for c in q:
                        vi = min(int(t_["vi"][c]), len(V) - 1); ni = min(int(t_["ni"][c]), len(N) - 1); ti_ = min(int(t_["ti"][c]), len(T) - 1)
                        pos.append((C @ V[vi]["p"].astype(float)) * scale); nrm.append(C @ N[ni]["n"].astype(float)); uv.append(T[ti_])
                tex = aex.tex(m["tex"], 256)
                if tex and tex[0] not in mid:
                    pass
                mk = "w_" + (tex[0] if tex else "_none")
                if mk not in mid:
                    mt = {"name": mk, "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 1.0}, "doubleSided": True}
                    if tex:
                        images.append({"uri": "../tex/" + tex[0]}); textures.append({"source": len(images) - 1}); mt["pbrMetallicRoughness"]["baseColorTexture"] = {"index": len(textures) - 1}
                        if tex[1]: mt["alphaMode"] = "MASK"; mt["alphaCutoff"] = 0.5
                    mats.append(mt); mid[mk] = len(mats) - 1
                ap.append({"attributes": {"POSITION": add(np.array(pos, np.float32), "VEC3", target=34962, minmax=True), "NORMAL": add(np.array(nrm, np.float32), "VEC3", target=34962), "TEXCOORD_0": add(np.array(uv, np.float32), "VEC2", target=34962)}, "material": mid[mk]})
            if ap:
                meshes_out.append({"primitives": ap})
                R = C @ (np.array(aeul, float).reshape(3, 3) if len(aeul) == 9 else M.euler_matrix([math.radians(x) for x in aeul])) @ C.T
                nodes.append({"name": "weapon%d" % len(att_nodes), "mesh": len(meshes_out) - 1, "translation": [float(x) for x in (C @ np.array(apos)) * scale], "rotation": [float(x) for x in mat2quat(R)]})
                nodes[1 + joint].setdefault("children", []).append(len(nodes) - 1); att_nodes.append(len(nodes) - 1)
        if not meshes_out: return False
        ibm = add(np.tile(np.eye(4, dtype=np.float32).T.flatten(), (nb, 1)), "MAT4")
        scene_nodes = [0]
        if prims:
            nodes.append({"name": "mesh", "mesh": 0, "skin": 0}); scene_nodes.append(len(nodes) - 1)
        g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": scene_nodes}], "nodes": nodes, "meshes": meshes_out, "materials": mats,
             "skins": [{"joints": list(range(1, nb + 1)), "inverseBindMatrices": ibm, "skeleton": 0}], "animations": anims,
             "accessors": accs, "bufferViews": views, "buffers": [{"uri": key + ".bin", "byteLength": len(buf)}]}
        if images: g["images"] = images; g["textures"] = textures
        json.dump(g, open(ex.OUT + "mesh/" + key + ".gltf", "w")); open(ex.OUT + "mesh/" + key + ".bin", "wb").write(buf); return True
