"""Builds assets/characters/diver.glb: a heavy dive suit as one skinned model.

Run from the project root:   blender -b --python tools/make_dive_suit.py

The suit is generated on the shared character skeleton, so every existing
animation drives it:
  - the padded canvas body is grown around the skeleton's bones, fused into
    one surface, given cloth folds at the joints, and takes its skin weights
    from the base character;
  - straps, cuffs and knee patches are raised bands of that same surface, so
    they bend with it;
  - the helmet, breastplate, chest unit, tanks, boots, hoses and lamps are
    rigid pieces bound to single bones.
Dirt is baked into vertex colours (darker in the folds and low on the legs).
Blender coordinates: Z up, the character faces -Y.
"""
import math
import os

import bmesh
import bpy
from mathutils import Vector, noise

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "assets", "characters", "player.glb")
TEX = os.path.join(ROOT, "assets", "characters", "src", "diver_tex")
OUT = os.path.join(ROOT, "assets", "characters", "diver.glb")

FINGER_WORDS = ("index", "middle", "ring", "pinky", "thumb")
TORSO_Y = 0.03
VOXEL = 0.009
PARTS = []


# ---------------------------------------------------------------- helpers

def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def apply_modifier(obj, name):
    activate(obj)
    bpy.ops.object.modifier_apply(modifier=name)


def fbm(p, scale, octaves=3):
    """Smooth blotchy noise in roughly -1..1."""
    total = 0.0
    amp = 1.0
    norm = 0.0
    q = Vector(p) * scale
    for _ in range(octaves):
        total += amp * noise.noise(q)
        norm += amp
        amp *= 0.5
        q = q * 2.03 + Vector((11.3, 5.7, 3.1))
    return total / norm


def new_object(name, verts, faces, smooth=True):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = smooth
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def lathe(name, profile, origin, axis="Z", segs=40, scale=(1.0, 1.0)):
    """Spins a (radius, height) profile round an axis. `scale` squashes the
    two radial directions, for oval shapes."""
    verts = []
    faces = []
    ox, oy, oz = origin
    for r, h in profile:
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            u = r * math.cos(a) * scale[0]
            v = r * math.sin(a) * scale[1]
            if axis == "Z":
                verts.append((ox + u, oy + v, oz + h))
            elif axis == "Y":
                verts.append((ox + u, oy + h, oz + v))
            else:
                verts.append((ox + h, oy + u, oz + v))
    for i in range(len(profile) - 1):
        for s in range(segs):
            a = i * segs + s
            b = i * segs + (s + 1) % segs
            faces.append((a, b, (i + 1) * segs + (s + 1) % segs, (i + 1) * segs + s))
    return new_object(name, verts, faces)


def ring(name, origin, big_r, small_r, axis="Z", segs=40, scale=(1.0, 1.0)):
    prof = [(big_r + small_r * math.cos(t), small_r * math.sin(t))
            for t in [2.0 * math.pi * i / 12 for i in range(13)]]
    return lathe(name, prof, origin, axis, segs, scale)


def bolt(name, origin, axis, radius=0.012, height=0.012):
    return lathe(name, [(0.0, 0.0), (radius, 0.0), (radius, height), (0.0, height)], origin, axis, 6)


def box(name, centre, size, bevel=0.012, rot=(0.0, 0.0, 0.0)):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES", profile=0.5)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = centre
    obj.rotation_euler = rot
    bpy.context.collection.objects.link(obj)
    activate(obj)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def ellipsoid(name, centre, radii, keep=None, thickness=0.0, segs=36):
    """A stretched sphere. `keep(x, y, z)` trims it; `thickness` makes the
    remaining shell solid."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=segs // 2, radius=1.0)
    for v in bm.verts:
        v.co.x = centre[0] + v.co.x * radii[0]
        v.co.y = centre[1] + v.co.y * radii[1]
        v.co.z = centre[2] + v.co.z * radii[2]
    if keep is not None:
        doomed = [v for v in bm.verts if not keep(v.co.x, v.co.y, v.co.z)]
        bmesh.ops.delete(bm, geom=doomed, context="VERTS")
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if thickness > 0.0:
        m = obj.modifiers.new("Solid", "SOLIDIFY")
        m.thickness = thickness
        m.offset = 1.0
        apply_modifier(obj, "Solid")
    return obj


def tube(name, points, radius, segs=10, samples=8, ribs=0.0):
    """A hose through the given points (smoothed). `ribs` is the spacing of
    corrugations, 0 for a plain hose."""
    pts = [Vector(p) for p in points]
    path = []
    ext = [pts[0]] + pts + [pts[-1]]
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        steps = samples
        if ribs > 0.0:
            steps = max(samples, int((p2 - p1).length / (ribs * 0.5)))
        for k in range(steps):
            t = k / steps
            path.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                               + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    path.append(pts[-1])
    verts = []
    faces = []
    normal = Vector((0.0, 0.0, 1.0))
    for i, p in enumerate(path):
        tangent = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        side = tangent.cross(normal)
        if side.length < 1e-4:
            side = tangent.cross(Vector((1.0, 0.0, 0.0)))
        side.normalize()
        normal = side.cross(tangent).normalized()
        r = radius * (1.0 if ribs <= 0.0 or i % 2 == 0 else 0.8)
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            verts.append(tuple(p + (side * math.cos(a) + normal * math.sin(a)) * r))
    for i in range(len(path) - 1):
        for s in range(segs):
            a = i * segs + s
            b = i * segs + (s + 1) % segs
            faces.append((a, b, (i + 1) * segs + (s + 1) % segs, (i + 1) * segs + s))
    return new_object(name, verts, faces)


def loft(name, rings, thickness):
    """Skins a surface through closed rings of points (all the same length),
    then gives it thickness inwards."""
    n = len(rings[0])
    verts = [p for r in rings for p in r]
    faces = []
    for i in range(len(rings) - 1):
        for k in range(n):
            a = i * n + k
            b = i * n + (k + 1) % n
            faces.append((a, b, (i + 1) * n + (k + 1) % n, (i + 1) * n + k))
    obj = new_object(name, verts, faces)
    m = obj.modifiers.new("Solid", "SOLIDIFY")
    m.thickness = thickness
    m.offset = -1.0
    apply_modifier(obj, "Solid")
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def image_material(name, diff, normal=None, rough=0.8, metal=0.0, normal_strength=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.join(TEX, diff))
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if normal:
        ntex = m.node_tree.nodes.new("ShaderNodeTexImage")
        ntex.image = bpy.data.images.load(os.path.join(TEX, normal))
        ntex.image.colorspace_settings.name = "Non-Color"
        nmap = m.node_tree.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = normal_strength
        m.node_tree.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        m.node_tree.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def flat_material(name, color, rough, metal=0.0, emission=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 1.0
    return m


def box_uv(obj, scale):
    """Projects UVs from the axis each face mostly points along, at a fixed
    real-world scale, so textures tile evenly whatever the shape."""
    mesh = obj.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv = mesh.uv_layers[0].data
    for poly in mesh.polygons:
        n = poly.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            if ax == 0:
                uv[li].uv = (co.y / scale, co.z / scale)
            elif ax == 1:
                uv[li].uv = (co.x / scale, co.z / scale)
            else:
                uv[li].uv = (co.x / scale, co.y / scale)


def paint(obj, shade):
    """Fills the vertex-colour layer; `shade(vertex) -> (r, g, b)`."""
    mesh = obj.data
    layer = mesh.color_attributes.get("Col") or mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for v in mesh.vertices:
        r, g, b = shade(v)
        layer.data[v.index].color = (r, g, b, 1.0)
    mesh.color_attributes.active_color = layer
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("Col")


def worn(v):
    """Patchy tarnish for metal and leather."""
    p = v.co
    k = 0.8 + 0.2 * fbm(p, 7.0)
    rust = max(0.0, fbm(p + Vector((3.0, 1.0, 7.0)), 4.0) - 0.12) * 2.2
    return (k * (1.0 - 0.25 * rust), k * (1.0 - 0.5 * rust), k * (1.0 - 0.68 * rust))


def clean(_v):
    return (1.0, 1.0, 1.0)


def part(obj, bone, material, uv_scale=0.3, shade=worn):
    """Finishes a rigid piece: one material, UVs, dirt, and full weight to one bone."""
    obj.data.materials.clear()
    obj.data.materials.append(material)
    box_uv(obj, uv_scale)
    paint(obj, shade)
    group = obj.vertex_groups.new(name=bone)
    group.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    PARTS.append(obj)
    return obj


# ---------------------------------------------------------------- the body

def add_ball(bm, centre, radii):
    res = bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
    for v in res["verts"]:
        v.co = Vector((centre[0] + v.co.x * radii[0], centre[1] + v.co.y * radii[1], centre[2] + v.co.z * radii[2]))


def add_chain(bm, a, b, ra, rb):
    """A run of overlapping balls from a to b; fused later into one limb."""
    a = Vector(a)
    b = Vector(b)
    if isinstance(ra, (int, float)):
        ra = (ra, ra, ra)
    if isinstance(rb, (int, float)):
        rb = (rb, rb, rb)
    n = max(1, math.ceil((b - a).length / (0.35 * min(min(ra), min(rb)))))
    for i in range(n + 1):
        t = i / n
        add_ball(bm, a.lerp(b, t), tuple(ra[k] + (rb[k] - ra[k]) * t for k in range(3)))


def build_body(arm):
    """Returns (object, limb list). Limbs are (a, b, radius_a, radius_b,
    fold_at_a, fold_at_b) and drive where the cloth folds go."""
    bones = arm.data.bones
    mesh = bpy.data.meshes.new("DiveSuit")
    bm = bmesh.new()
    limbs = []
    # Torso: stacked ovals from hips to shoulders, then a neck stub that the
    # breastplate hides.
    stations = [(0.91, 0.18, 0.148), (0.98, 0.198, 0.158), (1.09, 0.192, 0.152), (1.22, 0.208, 0.165),
                (1.36, 0.214, 0.166), (1.46, 0.185, 0.145)]
    for (z0, x0, y0), (z1, x1, y1) in zip(stations, stations[1:]):
        add_chain(bm, (0.0, TORSO_Y, z0), (0.0, TORSO_Y, z1), (x0, y0, 0.1), (x1, y1, 0.1))
    add_chain(bm, (0.0, TORSO_Y, 1.46), (0.0, TORSO_Y, 1.6), 0.1, 0.095)
    for s in ("l", "r"):
        shoulder = bones["upperarm_" + s].head_local
        elbow = bones["lowerarm_" + s].head_local
        wrist = bones["hand_" + s].head_local
        hip = bones["thigh_" + s].head_local
        knee = bones["calf_" + s].head_local
        ankle = bones["foot_" + s].head_local
        add_ball(bm, shoulder, (0.098, 0.098, 0.098))
        # Hips sit a little wide so the legs stay two separate trouser legs.
        hip = hip + Vector((0.014 if hip.x > 0.0 else -0.014, 0.0, 0.0))
        along = (wrist - elbow).normalized()
        cuff = wrist - along * 0.055
        for a, b, ra, rb, fa, fb in ((shoulder, elbow, 0.094, 0.083, 0.45, 1.0), (elbow, cuff, 0.081, 0.06, 1.0, 0.7),
                                     (hip, knee, 0.104, 0.097, 0.6, 1.0), (knee, ankle, 0.095, 0.08, 1.0, 0.9)):
            add_chain(bm, a, b, ra, rb)
            limbs.append((Vector(a), Vector(b), ra, rb, fa, fb))
        # The sleeve narrows into the glove's gauntlet.
        add_chain(bm, cuff, wrist - along * 0.01, 0.06, 0.04)
    bm.to_mesh(mesh)
    bm.free()
    suit = bpy.data.objects.new("DiveSuit", mesh)
    bpy.context.collection.objects.link(suit)

    fuse = suit.modifiers.new("Fuse", "REMESH")
    fuse.mode = "VOXEL"
    fuse.voxel_size = VOXEL
    fuse.use_smooth_shade = True
    apply_modifier(suit, "Fuse")
    smooth = suit.modifiers.new("Smooth", "SMOOTH")
    smooth.factor = 0.6
    smooth.iterations = 5
    apply_modifier(suit, "Smooth")
    return suit, limbs


def build_gloves(arm):
    """Rubber gloves as their own finer surface, so the fingers stay
    separate. Each starts with a gauntlet that swallows the sleeve end."""
    bones = arm.data.bones
    mesh = bpy.data.meshes.new("Gloves")
    bm = bmesh.new()
    for s in ("l", "r"):
        elbow = bones["lowerarm_" + s].head_local
        wrist = bones["hand_" + s].head_local
        knuckle = bones["middle_01_" + s].head_local
        along = (wrist - elbow).normalized()
        add_chain(bm, wrist - along * 0.075, wrist - along * 0.01, 0.071, 0.056)
        add_chain(bm, wrist - along * 0.01, wrist + along * 0.02, 0.056, (0.044, 0.046, 0.03))
        add_chain(bm, wrist + along * 0.02, knuckle, (0.04, 0.046, 0.028), (0.03, 0.047, 0.021))
        for b in bones:
            if b.name.endswith("_" + s) and "leaf" not in b.name and any(w in b.name for w in FINGER_WORDS):
                r = 0.0135 if "thumb" in b.name else 0.0112
                add_chain(bm, b.head_local, b.tail_local, r, r * 0.95)
    bm.to_mesh(mesh)
    bm.free()
    gloves = bpy.data.objects.new("Gloves", mesh)
    bpy.context.collection.objects.link(gloves)
    fuse = gloves.modifiers.new("Fuse", "REMESH")
    fuse.mode = "VOXEL"
    fuse.voxel_size = 0.004
    fuse.use_smooth_shade = True
    apply_modifier(gloves, "Fuse")
    smooth = gloves.modifiers.new("Smooth", "SMOOTH")
    smooth.factor = 0.5
    smooth.iterations = 3
    apply_modifier(gloves, "Smooth")
    thin = gloves.modifiers.new("Thin", "DECIMATE")
    thin.ratio = 0.5
    apply_modifier(gloves, "Thin")
    for p in gloves.data.polygons:
        p.use_smooth = True
    return gloves


def add_folds(suit, limbs):
    """Canvas bunches into rings at the elbows, knees, wrists and waist.
    Returns how deep in a fold each vertex sits (-1 valley .. 1 ridge)."""
    mesh = suit.data
    depth = [0.0] * len(mesh.vertices)
    for v in mesh.vertices:
        p = v.co.copy()
        best = None
        for li, (a, b, ra, rb, fa, fb) in enumerate(limbs):
            d = b - a
            t = max(0.0, min(1.0, (p - a).dot(d) / d.length_squared))
            rel = p - (a + d * t)
            dist = rel.length
            r = ra + (rb - ra) * t
            if dist < r * 1.35 and (best is None or dist / r < best[0]):
                best = (dist / r, t * d.length, d.length, fa, fb, rel, li)
        wobble = fbm(p, 4.0, 2)
        stretch = 1.0 + 0.35 * fbm(p + Vector((0.0, 4.0, 0.0)), 2.5, 2)
        if best is not None:
            _, s, length, fa, fb, rel, li = best
            env = 0.1 + 0.9 * (fa * math.exp(-(s / 0.11) ** 2) + fb * math.exp(-((length - s) / 0.11) ** 2))
            # Each limb's creases lean their own way, so they read as
            # crumpled cloth and not as hoops.
            lean = Vector((0.55, 1.0, 0.45)).normalized() * (10.0 if li % 2 == 0 else -10.0)
            fold = math.sin(2.0 * math.pi * s / (0.052 * stretch) + 5.0 * wobble + rel.dot(lean))
            amp = 0.0095
        elif abs(p.x) < 0.27 and 0.9 < p.z < 1.45:
            env = 0.1 + 0.9 * math.exp(-((p.z - 1.14) / 0.075) ** 2)
            fold = math.sin(2.0 * math.pi * p.z / (0.06 * stretch) + 5.0 * wobble + 7.0 * p.x)
            amp = 0.0065
        else:
            continue
        fold *= 0.6 + 0.4 * fbm(p + Vector((5.0, 0.0, 0.0)), 9.0, 2)
        depth[v.index] = fold * env
        v.co = p + v.normal * (amp * env * fold)
    # Broad sag so nothing is perfectly round.
    tex = bpy.data.textures.new("Sag", "CLOUDS")
    tex.noise_scale = 0.14
    tex.noise_depth = 2
    sag = suit.modifiers.new("Sag", "DISPLACE")
    sag.texture = tex
    sag.texture_coords = "GLOBAL"
    sag.direction = "NORMAL"
    sag.mid_level = 0.5
    sag.strength = 0.016
    apply_modifier(suit, "Sag")
    soften = suit.modifiers.new("Soften", "SMOOTH")
    soften.factor = 0.5
    soften.iterations = 1
    apply_modifier(suit, "Soften")
    for p in suit.data.polygons:
        p.use_smooth = True
    return depth


def skin(suit, body, blur=4):
    """Copies skin weights from the base character, then tidies them."""
    transfer = suit.modifiers.new("Weights", "DATA_TRANSFER")
    transfer.object = body
    transfer.use_vert_data = True
    transfer.data_types_verts = {"VGROUP_WEIGHTS"}
    transfer.vert_mapping = "POLYINTERP_NEAREST"
    activate(suit)
    bpy.ops.object.datalayout_transfer(modifier="Weights")
    bpy.ops.object.modifier_apply(modifier="Weights")

    mesh = suit.data
    names = [g.name for g in suit.vertex_groups]
    index = {n: i for i, n in enumerate(names)}
    remap = {}
    for i, n in enumerate(names):
        # The helmet is bolted to the chest, so nothing follows the head.
        if n in ("neck_01", "head", "head_leaf"):
            remap[i] = index["spine_03"]
        elif n.startswith("ball"):
            remap[i] = index["foot_" + n[-1]]
    weights = []
    for v in mesh.vertices:
        d = {}
        for g in v.groups:
            if g.weight > 0.001:
                k = remap.get(g.group, g.group)
                d[k] = d.get(k, 0.0) + g.weight
        weights.append(d)
    near = [[] for _ in mesh.vertices]
    for e in mesh.edges:
        a, b = e.vertices
        near[a].append(b)
        near[b].append(a)
    # The source model is coarse; blur the weights so joints bend smoothly.
    for _ in range(blur):
        blurred = []
        for i, d in enumerate(weights):
            n = len(near[i])
            if n == 0:
                blurred.append(d)
                continue
            out = {k: w * 0.4 for k, w in d.items()}
            share = 0.6 / n
            for j in near[i]:
                for k, w in weights[j].items():
                    out[k] = out.get(k, 0.0) + w * share
            blurred.append(out)
        weights = blurred
    suit.vertex_groups.clear()
    groups = [suit.vertex_groups.new(name=n) for n in names]
    pelvis = index["pelvis"]
    for i, d in enumerate(weights):
        top = sorted(d.items(), key=lambda kv: -kv[1])[:4]
        total = sum(w for _, w in top)
        if total < 1e-6:
            top = [(pelvis, 1.0)]
            total = 1.0
        for k, w in top:
            groups[k].add([i], w / total, "REPLACE")


def cut(bm, axis, value, where):
    """Slices the faces chosen by `where(centre)` with a plane, so a band can
    have a clean edge there."""
    faces = [f for f in bm.faces if where(f.calc_center_median())]
    geom = list({v for f in faces for v in f.verts}) + list({e for f in faces for e in f.edges}) + faces
    co = [0.0, 0.0, 0.0]
    no = [0.0, 0.0, 0.0]
    co[axis] = value
    no[axis] = 1.0
    bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=co, plane_no=no)


def raise_band(bm, where, height, material):
    """Lifts a copy of the chosen faces off the surface as a strap or patch.
    The copy keeps the skin weights, so it bends with the suit."""
    bm.normal_update()
    faces = [f for f in bm.faces if f.material_index == 0 and where(f.calc_center_median(), f.normal)]
    if not faces:
        return
    dup = bmesh.ops.duplicate(bm, geom=faces)
    new_faces = [g for g in dup["geom"] if isinstance(g, bmesh.types.BMFace)]
    new_verts = list({v for f in new_faces for v in f.verts})
    normals = {v: v.normal.copy() for v in new_verts}
    for v in new_verts:
        v.co += normals[v] * height
    for f in new_faces:
        f.material_index = material
    # Turn the band's open edge down into the cloth so it reads as thick.
    border = [e for e in {e for f in new_faces for e in f.edges} if len(e.link_faces) == 1]
    if border:
        origin = {}
        for e in border:
            for v in e.verts:
                origin[tuple(round(c, 6) for c in v.co)] = normals[v]
        ext = bmesh.ops.extrude_edge_only(bm, edges=border)
        for g in ext["geom"]:
            if isinstance(g, bmesh.types.BMVert):
                n = origin.get(tuple(round(c, 6) for c in g.co))
                if n is not None:
                    g.co -= n * (height + 0.004)
            elif isinstance(g, bmesh.types.BMFace):
                g.material_index = material


def add_bands(suit):
    mesh = suit.data
    bm = bmesh.new()
    bm.from_mesh(mesh)

    def arm(c):
        return c.z > 1.3 and abs(c.x) > 0.24

    def torso(c):
        return abs(c.x) < 0.27 and 0.9 < c.z < 1.5

    def leg(c):
        return c.z < 0.86

    def knee(c):
        return 0.4 < c.z < 0.65

    for x in (0.3, 0.345, 0.545, 0.585, 0.628, 0.672):
        cut(bm, 0, x, arm)
        cut(bm, 0, -x, arm)
    for z in (1.0, 1.066):
        cut(bm, 2, z, torso)
    for x in (0.08, 0.125):
        cut(bm, 0, x, torso)
        cut(bm, 0, -x, torso)
    for z in (0.25, 0.43, 0.62):
        cut(bm, 2, z, leg)
    for x in (0.05, 0.175):
        cut(bm, 0, x, knee)
        cut(bm, 0, -x, knee)
    # The sleeve end tucks into the glove.
    for f in bm.faces:
        if abs(f.calc_center_median().x) > 0.672:
            f.material_index = 1
    leather = 2
    raise_band(bm, lambda c, n: torso(c) and 1.0 < c.z < 1.066, 0.006, leather)
    raise_band(bm, lambda c, n: torso(c) and 1.066 < c.z < 1.46 and 0.08 < abs(c.x) < 0.125, 0.005, leather)
    raise_band(bm, lambda c, n: arm(c) and 0.3 < abs(c.x) < 0.345, 0.005, leather)
    raise_band(bm, lambda c, n: arm(c) and 0.545 < abs(c.x) < 0.585, 0.005, leather)
    raise_band(bm, lambda c, n: arm(c) and 0.628 < abs(c.x) < 0.672, 0.007, 1)
    raise_band(bm, lambda c, n: leg(c) and 0.43 < c.z < 0.62 and 0.05 < abs(c.x) < 0.175 and n.y < -0.2, 0.007, leather)
    raise_band(bm, lambda c, n: leg(c) and c.z < 0.25, 0.006, leather)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True


# ---------------------------------------------------------------- build

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module="io_scene_gltf2")
    # 'BLENDER' keeps each bone's own axes, so the rest pose survives export.
    bpy.ops.import_scene.gltf(filepath=SRC, bone_heuristic="BLENDER")
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent == arm)
    for o in list(bpy.data.objects):
        if o not in (arm, body):
            bpy.data.objects.remove(o, do_unlink=True)

    canvas = image_material("canvas", "canvas_diff.jpg", "canvas_nor.jpg", rough=0.93, normal_strength=1.5)
    rubber = flat_material("rubber", (0.03, 0.03, 0.032), 0.62)
    leather = image_material("leather", "leather_diff.jpg", "leather_nor.jpg", rough=0.6)
    copper = image_material("copper", "copper_diff.jpg", "copper_nor.jpg", rough=0.46, metal=1.0, normal_strength=0.7)
    brass = image_material("brass", "brass_diff.jpg", None, rough=0.44, metal=1.0)
    lead = flat_material("lead", (0.13, 0.135, 0.135), 0.62, 0.85)
    glass = flat_material("glass", (0.004, 0.005, 0.006), 0.05, 0.3)
    dial = flat_material("dial", (0.75, 0.71, 0.58), 0.4)
    lens = flat_material("lens", (0.035, 0.034, 0.03), 0.1, 0.0, emission=(1.0, 0.94, 0.78))

    # ---- the padded body ------------------------------------------------
    suit, limbs = build_body(arm)
    depth = add_folds(suit, limbs)
    # Fold depth rides along as a vertex group so it survives thinning.
    fold_group = suit.vertex_groups.new(name="fold")
    for i, d in enumerate(depth):
        fold_group.add([i], 0.5 + 0.5 * max(-1.0, min(1.0, d)), "REPLACE")
    thin = suit.modifiers.new("Thin", "DECIMATE")
    thin.ratio = 0.6
    apply_modifier(suit, "Thin")
    print("BODY verts=%d" % len(suit.data.vertices))
    fold_layer = suit.data.attributes.new("fold_depth", "FLOAT", "POINT")
    gi = suit.vertex_groups["fold"].index
    for v in suit.data.vertices:
        w = [g.weight for g in v.groups if g.group == gi]
        fold_layer.data[v.index].value = (w[0] - 0.5) * 2.0 if w else 0.0
    suit.vertex_groups.clear()
    skin(suit, body)
    for m in (canvas, rubber, leather):
        suit.data.materials.append(m)
    add_bands(suit)
    box_uv(suit, 0.3)
    fold_layer = suit.data.attributes["fold_depth"]
    folds = [fold_layer.data[i].value for i in range(len(suit.data.vertices))]

    # Dirt: darker in the folds, grubbier and wetter towards the boots.
    def grime(v):
        p = v.co
        d = folds[v.index]
        k = 0.78 + 0.16 * fbm(p, 6.0)
        k *= 1.0 - 0.3 * max(0.0, -d) + 0.06 * max(0.0, d)
        k *= 0.66 + 0.34 * min(1.0, max(0.0, (p.z - 0.15) / 0.75))
        stain = max(0.0, fbm(p + Vector((2.0, 9.0, 4.0)), 3.2) + 0.02) * 1.7
        return (k * (1.0 - 0.3 * stain), k * (1.0 - 0.42 * stain), k * (1.0 - 0.55 * stain))

    paint(suit, grime)
    suit.data.attributes.remove(suit.data.attributes["fold_depth"])

    gloves = build_gloves(arm)
    skin(gloves, body, 2)
    gloves.data.materials.append(rubber)
    box_uv(gloves, 0.3)
    paint(gloves, lambda v: (0.82 + 0.18 * fbm(v.co, 9.0),) * 3)
    PARTS.append(gloves)

    # ---- helmet (bolted to the breastplate, as on a real standard dress) --
    hc = (0.0, 0.015, 1.745)
    helmet_from = len(PARTS)
    part(lathe("HelmetDome", [(0.178, -0.23), (0.19, -0.2), (0.2, -0.15), (0.222, -0.08), (0.24, 0.0), (0.243, 0.06),
                              (0.232, 0.12), (0.205, 0.17), (0.16, 0.21), (0.1, 0.236), (0.04, 0.248), (0.0, 0.25)],
               hc, "Z", 48), "spine_03", copper)
    part(ring("HelmetBand", (hc[0], hc[1], hc[2] - 0.2), 0.192, 0.014, "Z", 48), "spine_03", brass)
    part(ring("HelmetSeam", (hc[0], hc[1], hc[2] + 0.06), 0.243, 0.006, "Z", 48), "spine_03", brass)
    part(lathe("TopPortBody", [(0.0, 0.0), (0.05, 0.0), (0.05, 0.035), (0.036, 0.045), (0.0, 0.045)],
               (hc[0], hc[1] - 0.05, hc[2] + 0.235), "Z", 20), "spine_03", brass)
    # Front faceplate: a short barrel, a flange with bolts, dark glass.
    fy = hc[1] - 0.205
    fz = hc[2] - 0.005
    part(lathe("FaceBarrel", [(0.118, 0.07), (0.118, 0.0), (0.126, -0.004)], (hc[0], fy, fz), "Y", 36), "spine_03", copper)
    part(lathe("FaceFlange", [(0.094, -0.004), (0.094, -0.03), (0.142, -0.03), (0.142, -0.012), (0.126, -0.004)],
               (hc[0], fy, fz), "Y", 36), "spine_03", brass)
    part(lathe("FaceGlass", [(0.0, -0.016), (0.095, -0.016)], (hc[0], fy, fz), "Y", 36), "spine_03", glass, shade=clean)
    for i in range(10):
        a = 2.0 * math.pi * (i + 0.5) / 10
        part(bolt("FaceBolt", (hc[0] + 0.119 * math.cos(a), fy - 0.03, fz + 0.119 * math.sin(a)), "Y", 0.011, -0.012), "spine_03", brass)
    # Side ports with guard bars; an exhaust valve on one cheek.
    for sx in (-1.0, 1.0):
        px = sx * 0.2
        py = hc[1] - 0.02
        pz = hc[2] + 0.015
        part(lathe("SideBarrel", [(0.076, 0.0), (0.076, sx * 0.05), (0.09, sx * 0.05), (0.09, sx * 0.064), (0.062, sx * 0.064)],
                   (px, py, pz), "X", 28), "spine_03", brass)
        part(lathe("SideGlass", [(0.0, sx * 0.056), (0.064, sx * 0.056)], (px, py, pz), "X", 28), "spine_03", glass, shade=clean)
        for k in (-0.03, 0.0, 0.03):
            part(box("SideBar", (px + sx * 0.068, py + k, pz), (0.008, 0.008, 0.15), 0.0), "spine_03", brass)
    part(lathe("Exhaust", [(0.0, 0.0), (0.034, 0.0), (0.034, 0.03), (0.045, 0.03), (0.045, 0.045), (0.0, 0.045)],
               (0.14, hc[1] + 0.12, hc[2] - 0.08), "Y", 16), "spine_03", brass)

    part(ring("Collar", (0.0, hc[1], 1.535), 0.19, 0.022, "Z", 48), "spine_03", brass)
    for i in range(12):
        a = 2.0 * math.pi * i / 12
        part(bolt("CollarStud", (0.215 * math.cos(a), hc[1] + 0.215 * math.sin(a), 1.535), "Z", 0.013, 0.03), "spine_03", brass)
    # A real helmet is not much wider than the shoulders' half-span: shrink
    # the whole assembly about the neck ring.
    HELMET = 0.8
    neck = Vector((0.0, hc[1], 1.535))
    LIFT = 0.03
    for obj in PARTS[helmet_from:]:
        for v in obj.data.vertices:
            v.co = neck + (v.co - neck) * HELMET + Vector((0.0, 0.0, LIFT))

    # ---- breastplate: a plate sloping from the neck ring over chest and shoulders
    top_z = 1.535 + LIFT
    top_r = 0.19 * HELMET

    def rim_point(a):
        # Wide over the shoulders, with a bib that dips down the chest.
        sa = math.sin(a)
        ry = 0.178 if sa < 0.0 else 0.172
        return Vector((0.292 * math.cos(a), 0.025 + ry * sa, 1.405 - 0.1 * max(0.0, -sa) ** 2))

    def plate_point(a, t):
        edge = rim_point(a)
        start = Vector((top_r * math.cos(a), hc[1] + top_r * math.sin(a), top_z))
        p = start.lerp(edge, t)
        p.z = top_z - (top_z - edge.z) * t ** 2.3
        return p

    SEG = 56
    angles = [2.0 * math.pi * i / SEG for i in range(SEG)]
    part(loft("Corselet", [[tuple(plate_point(a, t / 10.0)) for a in angles] for t in range(11)], 0.012), "spine_03", copper)
    rim = [tuple(plate_point(a, 1.0)) for a in angles]
    part(tube("CorseletRim", rim + rim[:2], 0.009, 8, 2), "spine_03", brass)
    for i in range(0, SEG, 4):
        x, y, z = plate_point(angles[i], 0.86)
        part(ellipsoid("RimStud", (x, y, z + 0.004), (0.011, 0.011, 0.011), segs=10), "spine_03", brass)

    # ---- chest unit, tanks and hoses --------------------------------------
    part(box("ChestUnit", (0.0, -0.175, 1.265), (0.19, 0.075, 0.17), 0.014), "spine_03", lead)
    part(box("ChestPlate", (0.0, -0.215, 1.3), (0.13, 0.008, 0.05), 0.003), "spine_03", brass)
    part(lathe("Gauge", [(0.0, 0.0), (0.036, 0.0), (0.036, -0.022), (0.0, -0.022)], (-0.045, -0.212, 1.225), "Y", 20), "spine_03", brass)
    part(lathe("GaugeFace", [(0.0, -0.023), (0.03, -0.023)], (-0.045, -0.212, 1.225), "Y", 20), "spine_03", dial, shade=clean)
    part(ring("ValveWheel", (0.05, -0.24, 1.225), 0.03, 0.006, "Y", 20), "spine_03", brass)
    part(lathe("ValveStem", [(0.0, 0.0), (0.009, 0.0), (0.009, -0.03), (0.0, -0.03)], (0.05, -0.212, 1.225), "Y", 8), "spine_03", brass)
    for sx in (-1.0, 1.0):
        part(box("UnitStrap", (sx * 0.075, -0.168, 1.37), (0.03, 0.012, 0.1), 0.003, (-0.12, 0.0, 0.0)), "spine_03", leather, 0.2)
        part(bolt("StrapStud", (sx * 0.075, -0.15, 1.415), "Y", 0.015, -0.026), "spine_03", brass)
        # Twin corrugated hoses from the chest unit up to the helmet.
        part(tube("Hose", [(sx * 0.095, -0.175, 1.3), (sx * 0.19, -0.2, 1.34), (sx * 0.265, -0.15, 1.47), (sx * 0.225, -0.03, 1.6),
                           (sx * 0.15, 0.07, 1.66)], 0.021, 10, 8, ribs=0.014), "spine_03", rubber)
        part(lathe("Tank", [(0.0, -0.24), (0.045, -0.235), (0.068, -0.2), (0.07, 0.15), (0.055, 0.19), (0.022, 0.21), (0.022, 0.235), (0.0, 0.235)],
                   (sx * 0.078, 0.262, 1.22), "Z", 24), "spine_03", lead)
        for bz in (1.1, 1.32):
            part(ring("TankBand", (sx * 0.078, 0.262, bz), 0.071, 0.006, "Z", 24), "spine_03", brass)
    part(box("TankBridge", (0.0, 0.262, 1.445), (0.2, 0.045, 0.03), 0.008), "spine_03", brass)
    part(box("TankPlate", (0.0, 0.205, 1.22), (0.2, 0.03, 0.3), 0.008), "spine_03", lead)
    part(tube("AirHose", [(0.0, 0.262, 1.46), (0.0, 0.29, 1.55), (0.0, 0.26, 1.65), (0.0, 0.195, 1.7)], 0.019, 10, 8, ribs=0.014), "spine_03", rubber)

    # ---- belt furniture, cuffs, boots -------------------------------------
    part(box("Buckle", (0.0, -0.137, 1.033), (0.075, 0.016, 0.08), 0.004), "spine_01", brass)
    part(box("Knife", (0.2, -0.045, 0.91), (0.03, 0.05, 0.24), 0.008, (0.1, 0.0, -0.1)), "pelvis", leather, 0.2)
    part(box("KnifeGrip", (0.212, -0.048, 1.055), (0.026, 0.03, 0.09), 0.006), "pelvis", brass)
    for s, sx in (("l", 1.0), ("r", -1.0)):
        part(ring("WristRing", (sx * 0.65, 0.074, 1.488), 0.073, 0.008, "X", 28), "lowerarm_" + s, brass)
        ax = sx * 0.124
        # Weighted boot: leather upper, lead sole, brass toe cap and straps.
        part(ellipsoid("BootUpper", (ax, 0.0, 0.075), (0.092, 0.168, 0.105), keep=lambda x, y, z: z > 0.03), "foot_" + s, leather, 0.2)
        part(lathe("BootSole", [(0.0, 0.0), (0.96, 0.0), (1.0, 0.008), (1.0, 0.046), (0.0, 0.046)], (ax, -0.008, 0.0), "Z", 32,
                   scale=(0.101, 0.182)), "foot_" + s, lead)
        part(ellipsoid("ToeCap", (ax, -0.118, 0.062), (0.083, 0.07, 0.062), keep=lambda x, y, z: z > 0.03), "foot_" + s, lead)
        for by in (-0.035, 0.055):
            part(lathe("BootStrap", [(1.0, -0.013), (1.03, -0.013), (1.03, 0.013), (1.0, 0.013)], (ax, by, 0.075), "Y", 24,
                       scale=(0.094, 0.105)), "foot_" + s, brass)
        part(ring("AnkleRing", (ax, 0.075, 0.245), 0.094, 0.009, "Z", 28), "calf_" + s, brass)

    # ---- shoulder floodlights ---------------------------------------------
    for sx in (-1.0, 1.0):
        lx = sx * 0.3
        lz = 1.69
        part(tube("LampArm", [(sx * 0.2, 0.03, 1.52), (sx * 0.27, 0.025, 1.58), (lx, 0.02, lz - 0.05)], 0.013), "spine_03", brass)
        part(lathe("LampBody", [(0.0, 0.07), (0.034, 0.07), (0.048, 0.052), (0.051, -0.035), (0.061, -0.043), (0.061, -0.056), (0.05, -0.056)],
                   (lx, -0.01, lz), "Y", 28), "spine_03", copper)
        part(lathe("LampLens", [(0.0, -0.05), (0.051, -0.05)], (lx, -0.01, lz), "Y", 28), "spine_03", lens, shade=clean)
        for k in (-0.02, 0.02):
            part(box("LampGuard", (lx + k, -0.068, lz), (0.005, 0.005, 0.12), 0.0), "spine_03", brass)

    # ---- join and export -------------------------------------------------
    for m in (copper, brass, lead, glass, dial, lens):
        suit.data.materials.append(m)
    bpy.ops.object.select_all(action="DESELECT")
    for p in PARTS:
        p.select_set(True)
    suit.select_set(True)
    bpy.context.view_layer.objects.active = suit
    bpy.ops.object.join()
    suit.data.use_auto_smooth = True
    suit.data.auto_smooth_angle = math.radians(46)
    layer = suit.data.color_attributes["Col"]
    suit.data.color_attributes.active_color = layer
    suit.data.color_attributes.render_color_index = suit.data.color_attributes.find("Col")
    suit.parent = arm
    am = suit.modifiers.new("Armature", "ARMATURE")
    am.object = arm
    bpy.data.objects.remove(body, do_unlink=True)

    tris = sum(len(p.vertices) - 2 for p in suit.data.polygons)
    print("SUIT verts=%d tris=%d materials=%s" % (len(suit.data.vertices), tris, [m.name for m in suit.data.materials]))
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animations=False, export_skins=True,
                              export_yup=True, export_apply=False, export_image_format="JPEG", export_colors=True)
    print("WROTE", OUT, os.path.getsize(OUT) // 1024, "KB")


main()
