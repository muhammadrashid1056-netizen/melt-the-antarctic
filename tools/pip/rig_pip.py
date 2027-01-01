"""Rigs Pip: one skinned mesh with a skeleton, from the free model "Cute Pinguin" by rizalale777 (CC BY 4.0).
Run: blender -b --factory-startup -P tools/pip/rig_pip.py -- <cute_pinguin.glb> <out.glb>
Import the result in Studio with Import 3D. Axes here: X his left, -Y forward, Z up; one unit is one stud before PipRig scales him.
Changed on the model: the ball eyes, lashes and brows are gone, the skin behind them is closed, and his face is drawn: flat shapes on the
skin, one set for every expression, each on a bone of its own. PipRig shows one and keeps the others inside his head."""
import bpy, sys, math, heapq
import bmesh
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=args[0])

def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

# The skeleton: name -> (parent, head, tail). All bones are laid out in the model's axes by PipRig, so only the heads matter.
EYE = {"L": Vector((0.444, -1.33, 3.06)), "R": Vector((-0.444, -1.33, 3.06))}
FRAMES = ("Open", "Left", "Right", "Puppy", "Half", "Angry", "Glad", "Line", "Squeeze", "Wide", "Heart", "Swirl")
BONES = {
    "Root": (None, (0, -0.35, 0), (0, -0.35, 0.3)),
    "Hips": ("Root", (0, -0.4, 0.45), (0, -0.4, 1.0)),
    "Spine": ("Hips", (0, -0.42, 1.1), (0, -0.44, 1.6)),
    "Chest": ("Spine", (0, -0.45, 1.75), (0, -0.48, 2.2)),
    "Head": ("Chest", (0, -0.48, 2.38), (0, -0.48, 3.4)),
    "BeakUp": ("Head", (0, -1.22, 2.84), (0, -1.6, 2.95)),
    "Jaw": ("Head", (0, -1.22, 2.80), (0, -1.6, 2.70)),
    "Tongue": ("Jaw", (0, -1.2, 2.71), (0, -1.55, 2.71)),
    "Tuft": ("Head", (0, -0.5, 4.15), (-0.2, -0.6, 4.4)),
    "TuftTip": ("Tuft", (-0.26, -0.8, 4.42), (-0.15, -0.6, 4.7)),
    "Tail": ("Hips", (0, 0.35, 0.45), (0, 0.8, 0.3)),
}
for s, k in (("L", 1), ("R", -1)):
    BONES["Flipper" + s] = ("Chest", (0.74 * k, -0.42, 2.22), (1.2 * k, -0.35, 1.95))
    BONES["FlipperTip" + s] = ("Flipper" + s, (1.25 * k, -0.33, 1.88), (1.7 * k, -0.2, 1.5))
    BONES["Foot" + s] = ("Root", (0.54 * k, -0.85, 0.16), (0.54 * k, -1.15, 0.02))

# The picture: the original one, with patches of the plain colours where no face uses it.
body = bpy.data.objects["Object_15"]
image = next(i for i in bpy.data.images if i.size[0] == 1024)
px = np.array(image.pixels[:]).reshape(1024, 1024, 4)
used = np.zeros((64, 64), bool)
uv = body.data.uv_layers.active.data
for p in body.data.polygons:
    c = np.array([uv[l].uv for l in p.loop_indices]) * 64
    lo, hi = np.floor(c.min(0) - .3).astype(int), np.ceil(c.max(0) + .3).astype(int)
    if (hi - lo).max() < 30:
        used[np.clip(lo[1], 0, 63):np.clip(hi[1], 1, 64), np.clip(lo[0], 0, 63):np.clip(hi[0], 1, 64)] = True
free = [(x, y) for y in range(1, 62) for x in range(1, 62) if not used[y:y + 2, x:x + 2].any()]
print("free patches", len(free))
def srgb(r, g, b): return (r / 255, g / 255, b / 255, 1)
COLORS = {"Beak": srgb(255, 174, 0), "Inside_Mouh": srgb(107, 0, 22), "Black": srgb(18, 18, 22), "Mouth": srgb(190, 84, 104), "White": srgb(255, 255, 255),
    "Blush": srgb(246, 158, 178), "Heart": srgb(236, 72, 108), "Water": srgb(120, 200, 246), "Red": srgb(224, 48, 52)}
spots, taken = {}, []
for name, color in COLORS.items():
    x, y = next(f for f in free if all(abs(f[0] - t[0]) > 2 or abs(f[1] - t[1]) > 2 for t in taken))
    taken.append((x, y)); px[y * 16:y * 16 + 32, x * 16:x * 16 + 32] = color; spots[name] = ((x + 1) / 64, (y + 1) / 64)
# Between the pieces the picture is dark, and that shows as thin lines on his white parts from afar: every piece's colour runs on outwards.
inside = np.zeros((1024, 1024), bool)
for p in body.data.polygons:
    c = np.array([uv[l].uv for l in p.loop_indices]) * 1024
    for i in range(1, len(c) - 1):
        q = c[[0, i, i + 1]]; lo = np.clip(np.floor(q.min(0)).astype(int), 0, 1023); hi = np.clip(np.ceil(q.max(0)).astype(int) + 1, 1, 1024)
        X, Y = np.meshgrid(np.arange(lo[0], hi[0]) + .5, np.arange(lo[1], hi[1]) + .5)
        d = (q[1, 1] - q[2, 1]) * (q[0, 0] - q[2, 0]) + (q[2, 0] - q[1, 0]) * (q[0, 1] - q[2, 1])
        if abs(d) < 1e-9: continue
        a = ((q[1, 1] - q[2, 1]) * (X - q[2, 0]) + (q[2, 0] - q[1, 0]) * (Y - q[2, 1])) / d
        b = ((q[2, 1] - q[0, 1]) * (X - q[2, 0]) + (q[0, 0] - q[2, 0]) * (Y - q[2, 1])) / d
        inside[lo[1]:hi[1], lo[0]:hi[0]] |= (a >= 0) & (b >= 0) & (a + b <= 1)
for x, y in taken: inside[y * 16:y * 16 + 32, x * 16:x * 16 + 32] = True
for axis, way in ((0, 1), (0, -1), (1, 1), (1, -1)):  # the outermost pixel of a piece is mixed with the dark already
    pass
edge = inside.copy()
for axis, way in ((0, 1), (0, -1), (1, 1), (1, -1)): edge &= np.roll(inside, way, axis)
inside = edge
while not inside.all():
    grown = inside.copy()
    for axis, way in ((0, 1), (0, -1), (1, 1), (1, -1)):
        new = np.roll(inside, way, axis) & ~grown
        px[new] = np.roll(px, way, axis)[new]; grown |= new
    inside = grown
sheet = bpy.data.images.new("PipColors", 1024, 1024)
sheet.pixels[:] = px.ravel(); sheet.pack()
material = bpy.data.materials.new("Pip"); material.use_nodes = True
shader = material.node_tree.nodes["Principled BSDF"]; shader.inputs["Roughness"].default_value = 0.8
tex = material.node_tree.nodes.new("ShaderNodeTexImage"); tex.image = sheet
material.node_tree.links.new(tex.outputs[0], shader.inputs[0])

# Weights of every piece, by place.
def world(o): return np.array([o.matrix_world @ v.co for v in o.data.vertices])
def setw(o, table):
    for name, w in table.items():
        g = o.vertex_groups.new(name=name)
        for i in np.nonzero(w > 0.004)[0]: g.add([int(i)], float(w[i]), "REPLACE")

def body_weights(o):
    P = world(o); n = len(P); key = {}; near = {}
    w = [key.setdefault(tuple(np.round(p, 4)), i) for i, p in enumerate(P)]
    for e in o.data.edges:
        a, b = (w[v] for v in e.vertices); d = float(np.linalg.norm(P[a] - P[b]))
        near.setdefault(a, []).append((b, d)); near.setdefault(b, []).append((a, d))
    def reach(start, most):  # how far along the skin from his flipper's tip
        dist = {start: 0.0}; q = [(0.0, start)]
        while q:
            d, v = heapq.heappop(q)
            if d > dist[v] or d > most: continue
            for u, l in near.get(v, []):
                if d + l < dist.get(u, 9): dist[u] = d + l; heapq.heappush(q, (d + l, u))
        return np.array([dist.get(w[i], 9.0) for i in range(n)])
    x, y, z = P.T; out = {}
    left = np.ones(n)
    for s, k in (("L", 1), ("R", -1)):
        tip = w[int(np.argmax(x * k))]; d = reach(tip, 2.2)
        # Along the arm, from the shoulder to the tip.
        a, b = np.array([0.72 * k, -0.45, 2.3]), P[tip]; along = ((P - a) @ (b - a)) / ((b - a) @ (b - a))
        arm = smooth(along, 0.02, 0.24) * (d < 1.55) * smooth(-d, -1.55, -1.25)
        arm *= np.where(abs(x) > 0.66, 1, 0)
        end = smooth(along, 0.4, 0.72)
        out["Flipper" + s] = arm * (1 - end); out["FlipperTip" + s] = arm * end; left -= arm
    left = np.clip(left, 0, 1)
    head = smooth(z, 2.3, 2.5)
    tuft = smooth(z, 4.16, 4.34) * (z > 4.1); tip = smooth(z, 4.34, 4.6)
    tail = smooth(y, 0.45, 0.72) * smooth(-z, -0.75, -0.4)
    low = (1 - head) * left
    hips, spine = 1 - smooth(z, 0.55, 1.35), smooth(z, 0.55, 1.35) * (1 - smooth(z, 1.45, 2.1)); chest = smooth(z, 1.45, 2.1)
    out.update({"Tuft": head * tuft * (1 - tip), "TuftTip": head * tuft * tip, "Head": head * (1 - tuft) * left, "Tail": low * hips * tail,
        "Hips": low * hips * (1 - tail), "Spine": low * spine, "Chest": low * chest})
    return out

def sides(o, name):
    x = world(o)[:, 0]; return {name + "L": (x > 0).astype(float), name + "R": (x < 0).astype(float)}
def beak(o):  # the foot of the beak stays on his face, so no gap opens there
    _, y, z = world(o).T; up = smooth(z, 2.775, 2.835); out = smooth(-y, 1.2, 1.42)
    return {"BeakUp": up * out, "Jaw": (1 - up) * out, "Head": 1 - out}
ones = lambda name: (lambda o: {name: np.ones(len(o.data.vertices))})
PIECES = {"Object_15": body_weights, "Object_10": beak, "Object_12": ones("Head"), "Object_36": ones("Tongue"), "Object_30": lambda o: sides(o, "Foot")}
FEWER = {"Object_30": 0.4, "Object_36": 0.6}

parts = []
for name, weigh in PIECES.items():
    o = bpy.data.objects[name]; m = o.matrix_world.copy(); o.parent = None; o.matrix_world = m
    bpy.context.view_layer.objects.active = o
    for other in bpy.context.selected_objects: other.select_set(False)
    o.select_set(True); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if name in FEWER:
        d = o.modifiers.new("d", "DECIMATE"); d.ratio = FEWER[name]; bpy.ops.object.modifier_apply(modifier="d")
    kind = o.data.materials[0].name.split(".")[0]
    if name != "Object_15":
        layer = o.data.uv_layers.active or o.data.uv_layers.new(name="UVMap")
        for l in layer.data: l.uv = spots[kind]
    o.data.uv_layers.active.name = "UVMap"
    table = weigh(o)
    setw(o, table); parts.append(o); print(name, sum(len(p.vertices) - 2 for p in o.data.polygons))

# The skin behind the old eyes is open: close it with a smooth patch.
def face_part(name, verts, faces, kinds, normals, bone):
    me = bpy.data.meshes.new(name); me.from_pydata(verts, [], faces); me.update()
    layer = me.uv_layers.new(name="UVMap")
    for p, kind in zip(me.polygons, kinds):
        p.use_smooth = True
        for l in p.loop_indices: layer.data[l].uv = spots[kind]
    me.normals_split_custom_set_from_vertices([n.normalized() for n in normals])
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    setw(o, {bone: np.ones(len(verts))}); parts.append(o); counts[name] = sum(len(f) - 2 for f in faces); return o
counts = {}

bm = bmesh.new(); bm.from_mesh(body.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4); bm.normal_update()
edges = {e for e in bm.edges if e.is_boundary}; patches = []
while edges:
    e = edges.pop(); loop = [e.verts[0], e.verts[1]]
    while True:
        nxt = next((x for x in loop[-1].link_edges if x in edges), None)
        if not nxt: break
        edges.discard(nxt); loop.append(nxt.other_vert(loop[-1]))
    if loop[0] == loop[-1]: loop.pop()
    mid = sum((v.co for v in loop), Vector()) / len(loop)
    print("hole", len(loop), tuple(round(c, 2) for c in mid))
    for s in "LR":
        if (mid - EYE[s]).length < 0.35 and len(loop) > 5:
            n = sum((v.normal for v in loop), Vector()).normalized()
            size = sum((v.co - mid).length for v in loop) / len(loop)
            # The rim's own slopes say how far the middle stands out.
            lift = sum((-(v.normal.dot((mid - v.co).normalized())) for v in loop), 0.0) / len(loop) * size * 0.5
            verts, faces, normals, rings = [], [], [], 3
            for j in range(rings):
                f = j / rings
                for v in loop:
                    verts.append(v.co.lerp(mid, f) + n * (abs(lift) * (1 - (1 - f) ** 2))); normals.append(v.normal.lerp(n, f))
            verts.append(mid + n * abs(lift)); normals.append(n); N = len(loop)
            for j in range(rings - 1):
                for i in range(N): k = (i + 1) % N; faces.append((j * N + i, j * N + k, (j + 1) * N + k, (j + 1) * N + i))
            for i in range(N): faces.append(((rings - 1) * N + i, (rings - 1) * N + (i + 1) % N, len(verts) - 1))
            a, b, c = (Vector(verts[q]) for q in faces[0][:3])
            if (b - a).cross(c - a).dot(n) < 0: faces = [f[::-1] for f in faces]
            face_part("Skin" + s, verts, faces, ["White"] * len(faces), normals, "Head"); patches.append((verts, faces))
print("patches", len(patches))
# One surface to draw on.
allv, allf = [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces]
bm.verts.index_update(); allf = [[v.index for v in f.verts] for f in bm.faces]
for verts, faces in patches:
    at = len(allv); allv += [Vector(v) for v in verts]; allf += [[i + at for i in f] for f in faces]
skin = BVHTree.FromPolygons(allv, allf)

# Drawing: a place on his face, and shapes round it in studs: u to the side (out: away from his beak; or across: as you see it), v up.
def spot_at(x, z):
    hits = [skin.ray_cast(Vector((x + dx, -4, z + dz)), Vector((0, 1, 0))) for dx in (-.14, 0, .14) for dz in (-.14, 0, .14)]
    n = sum((h[1] for h in hits if h[0] and h[0].y < 0), Vector()).normalized()
    c = skin.ray_cast(Vector((x, -4, z)), Vector((0, 1, 0)))[0]
    across = Vector((0, 0, 1)).cross(n).normalized(); return c, n, across, n.cross(across).normalized()
LAYER = 0.016
class Drawing:
    def __init__(self, bone, x, z, deep=0.9):
        self.bone, self.side = bone, 1 if x > 0 else -1
        self.c, self.n, self.across, self.up = spot_at(x, z)
        BONES[bone] = ("Head", tuple(self.c - self.n * deep), tuple(self.c)); self.v, self.f, self.k = [], [], []
    def put(self, u, v, layer):
        p = self.c + self.across * u + self.up * v
        hit = skin.ray_cast(p + self.n * 0.6, -self.n, 1.2)[0]
        self.v.append((hit or p) + self.n * LAYER * (layer + 1)); return len(self.v) - 1
    def face(self, ids, kind):
        a, b, c = (self.v[i] for i in ids[:3])
        self.f.append(tuple(ids) if (b - a).cross(c - a).dot(self.n) > 0 else tuple(ids[::-1])); self.k.append(kind)
    def fill(self, line, kind, layer=0, mid=None):
        mx, my = mid or (sum(p[0] for p in line) / len(line), sum(p[1] for p in line) / len(line))
        size = max(abs(x - mx) + abs(y - my) for x, y in line)
        rings = [[self.put(mx + (x - mx) * f, my + (y - my) * f, layer) for x, y in line] for f in ((1, 0.55) if size > 0.1 else (1,))]; m = self.put(mx, my, layer)
        for i in range(len(line)):
            k = (i + 1) % len(line)
            for a, b in zip(rings, rings[1:]): self.face((a[i], a[k], b[k], b[i]), kind)
            self.face((rings[-1][i], rings[-1][k], m), kind)
    def oval(self, x, y, rx, ry, kind, layer=0, n=0):
        n = n or max(10, min(28, int(8 + 90 * max(rx, ry))))
        self.fill([(x + rx * math.cos(a), y + ry * math.sin(a)) for a in (2 * math.pi * i / n for i in range(n))], kind, layer, (x, y))
    def stroke(self, path, wide, kind, layer=0, thin=1.0):  # a round brush; thin: the width at the ends
        P = [Vector(path[0])]; rows = []
        for a, b in zip(path, path[1:]):  # short pieces, so that it follows the skin
            a, b = Vector(a), Vector(b); n = max(1, math.ceil((b - a).length / 0.045)); P += [a.lerp(b, i / n) for i in range(1, n + 1)]
        for i, p in enumerate(P):
            d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized(); s = Vector((-d.y, d.x))
            w = wide / 2 * (thin + (1 - thin) * math.sin(math.pi * i / (len(P) - 1)) ** 0.6)
            rows.append([self.put(*(p + s * w), layer), self.put(*p, layer), self.put(*(p - s * w), layer)])
        for a, b in zip(rows, rows[1:]):
            self.face((a[0], a[1], b[1], b[0]), kind); self.face((a[1], a[2], b[2], b[1]), kind)
        for p in (P[0], P[-1]): self.oval(p.x, p.y, wide / 2 * thin, wide / 2 * thin, kind, layer, 8)
    def done(self): face_part(self.bone, self.v, self.f, self.k, [self.n] * len(self.v), self.bone)
def arc(x, y, rx, ry, a, b, n=12): return [(x + rx * math.cos(math.radians(a + (b - a) * i / n)), y + ry * math.sin(math.radians(a + (b - a) * i / n))) for i in range(n + 1)]
def clipped(rx, ry, cut, n=30):  # an oval under a line: cut(u) is its height
    return [(rx * math.cos(a), min(ry * math.sin(a), cut(rx * math.cos(a)))) for a in (2 * math.pi * i / n for i in range(n))]
def drop(x, y, r): return [(x + r * math.cos(a) * (1 if math.sin(a) < 0 else 1 - math.sin(a) ** 1.5), y + r * math.sin(a) * (1 if math.sin(a) < 0 else 1.9)) for a in (2 * math.pi * i / 18 for i in range(18))]
for s, k in (("L", 1), ("R", -1)):
    ex, ez = EYE[s].x, EYE[s].z
    def eye(frame): return Drawing("Eye" + frame + s, ex, ez)
    for frame, u in (("Open", 0), ("Left", .055), ("Right", -.055)):  # where he looks: his left, his right
        d = eye(frame); d.oval(u, 0, .19 - abs(u) * .25, .228, "Black"); d.oval(u * 1.9 - .06, .095, .07, .08, "White", 1); d.oval(u * 1.7 + .07, -.085, .034, .04, "White", 1); d.done()
    d = eye("Puppy"); d.oval(0, -.01, .225, .262, "Black", 1); d.oval(-.07, .09, .092, .1, "White", 2); d.oval(.085, -.05, .052, .056, "White", 2); d.oval(-.055, -.135, .036, .036, "White", 2); d.done()
    d = eye("Half"); d.fill(clipped(.19, .228, lambda u: .035), "Black", 0, (0, -.08)); d.stroke([(-.225, .035), (-.1, .045), (0, .048), (.1, .045), (.225, .035)], .042, "Black", 1); d.oval(-.07, -.045, .045, .045, "White", 2); d.done()
    slope = lambda u: .05 + .42 * u * k
    d = eye("Angry"); d.fill(clipped(.195, .22, slope), "Black", 0, (.03 * k, -.07)); d.stroke([(u, slope(u)) for u in (-.21, -.1, 0, .1, .21)], .05, "Black", 1); d.oval(-.03, -.05, .045, .045, "White", 2); d.done()
    d = eye("Glad"); d.stroke(arc(0, -.075, .2, .17, 12, 168), .058, "Black", 0, .6); d.done()
    d = eye("Line"); d.stroke(arc(0, .0, .2, .085, 192, 348), .05, "Black", 0, .6); d.done()
    d = eye("Squeeze"); d.stroke([(.17 * k, .125), (.02 * k, .065), (-.13 * k, 0)], .055, "Black", 0, .8); d.stroke([(-.13 * k, 0), (.02 * k, -.065), (.17 * k, -.125)], .055, "Black", 0, .8); d.done()
    d = eye("Wide"); d.oval(0, 0, .225, .262, "Black"); d.oval(0, 0, .188, .225, "White", 1); d.oval(0, 0, .062, .07, "Black", 2, 16); d.done()
    heart = [(.0135 * 16 * math.sin(a) ** 3, .0145 * (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a)) + .02) for a in (2 * math.pi * i / 32 for i in range(32))]
    d = eye("Heart"); d.fill(heart, "Heart", 0, (0, 0)); d.oval(-.09, .09, .045, .038, "White", 1, 14); d.done()
    d = eye("Swirl"); d.stroke([((.02 + .175 * i / 44) * math.cos(i / 44 * 2.6 * 2 * math.pi) * k, (.02 + .2 * i / 44) * math.sin(i / 44 * 2.6 * 2 * math.pi)) for i in range(45)], .03, "Black"); d.done()
    d = Drawing("Brow" + s, .50 * k, 3.47, 0.05); d.stroke(arc(0, -.06, .14, .085, 25, 155), .05, "Black", 0, .5); d.done()
    d = Drawing("Blush" + s, .74 * k, 2.83); d.oval(0, 0, .115, .07, "Blush"); d.done()
    d = Drawing("Tear" + s, .50 * k, 2.86, 0.05); d.fill(drop(0, -.03, .062), "Water", 3); d.oval(-.02, -.04, .016, .022, "White", 4, 8); d.done()
d = Drawing("Sweat", .60, 3.72, 0.05); d.fill(drop(0, 0, .105), "White"); d.fill(drop(0, 0, .085), "Water", 1); d.oval(-.03, -.02, .02, .032, "White", 2, 10); d.done()
d = Drawing("Anger", -.56, 3.78, 0.05)
for q in range(4):
    a = math.pi / 2 * q + .2; c, e = math.cos(a), math.sin(a)
    d.stroke([(x * c - y * e, x * e + y * c) for x, y in [(.045, .15), (.05, .085), (.085, .05), (.15, .045)]], .036, "Red", 0, .8)
d.done()

for o in bpy.context.selected_objects: o.select_set(False)
for o in parts:
    o.data.materials.clear(); o.data.materials.append(material); o.select_set(True)
bpy.context.view_layer.objects.active = bpy.data.objects["Object_15"]; bpy.ops.object.join()
pip = bpy.context.view_layer.objects.active; pip.name = pip.data.name = "PipBody"
for o in [o for o in bpy.data.objects if o != pip]: bpy.data.objects.remove(o)

arm = bpy.data.objects.new("PipRig", bpy.data.armatures.new("PipRig")); bpy.context.scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode="EDIT")
for name, (parent, head, tail) in BONES.items():
    b = arm.data.edit_bones.new(name); b.head, b.tail = head, tail; b.roll = 0
    if parent: b.parent = arm.data.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")
pip.parent = arm; mod = pip.modifiers.new("Armature", "ARMATURE"); mod.object = arm
bpy.context.view_layer.objects.active = pip
bpy.ops.object.vertex_group_limit_total(limit=4); bpy.ops.object.vertex_group_normalize_all(lock_active=False)
print("drawn", sum(counts.values()), counts)
pip.data.calc_loop_triangles()
print("triangles", len(pip.data.loop_triangles), "bones", len(BONES), "without weight", sum(1 for v in pip.data.vertices if not v.groups))
for o in bpy.data.objects: o.select_set(o in (pip, arm))
bpy.ops.export_scene.gltf(filepath=args[1], export_format="GLB", use_selection=True, export_animations=False, export_yup=True)
