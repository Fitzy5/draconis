"""Shapes, bone weights, painted textures and export for the people. Everything is in the pack's lengths, T-pose, front = -Y."""
import math
import re

import bpy
import bmesh
from mathutils import Matrix, Vector

from rig import MODELS, ROOT, SCALE

TEXTURE = 256
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def palette():
    text = (ROOT / "data" / "visuals" / "palette.tres").read_text()
    return {name: tuple(float(c) for c in rgb.split(",")[:3])
            for name, rgb in re.findall(r"^(\w+) = Color\((.*)\)$", text, re.M)}


COLORS = palette()


def smooth(low, high, value):
    t = min(1.0, max(0.0, (value - low) / (high - low)))
    return t * t * (3 - 2 * t)


class Body:
    """Collects the parts of one person. A part's material is "color", "color*shade" or "color*shade:pattern"; a color
    that starts with "@" is drawn in full brightness by the game (UnitLook.glow)."""

    def __init__(self, joints):
        self.joints = joints
        at = {bone: matrix.translation for bone, matrix in joints.items()}
        self.at = at
        self.points, self.weights, self.faces, self.materials = [], [], [], []

    # --- which bones a point follows ---

    def bone(self, name):
        return lambda p: {name: 1.0}

    def torso(self, p):
        up = smooth(self.at["spine"].z - 0.12, self.at["spine"].z + 0.12, p.z)
        top = smooth(self.at["chest"].z - 0.16, self.at["chest"].z + 0.12, p.z)
        return {"hips": 1 - up, "spine": up * (1 - top), "chest": up * top}

    def arm(self, side):
        sign = 1 if side == "l" else -1
        at = self.at

        def weigh(p):
            x = p.x * sign
            shoulder = at[f"upperarm.{side}"].x * sign
            elbow = at[f"lowerarm.{side}"].x * sign
            wrist = at[f"hand.{side}"].x * sign
            a = smooth(shoulder - 0.07, shoulder + 0.07, x)
            b = smooth(elbow - 0.07, elbow + 0.07, x)
            c = smooth(wrist - 0.04, wrist + 0.03, x)
            return {"chest": 1 - a, f"upperarm.{side}": a * (1 - b), f"lowerarm.{side}": a * b * (1 - c), f"hand.{side}": a * b * c}
        return weigh

    def leg(self, side):
        at = self.at

        def weigh(p):
            hip, knee, ankle = (at[f"{b}.{side}"].z for b in ("upperleg", "lowerleg", "foot"))
            a = 1 - smooth(hip - 0.08, hip + 0.1, p.z)
            b = 1 - smooth(knee - 0.09, knee + 0.09, p.z)
            c = 1 - smooth(ankle - 0.02, ankle + 0.1, p.z)
            return {"hips": 1 - a, f"upperleg.{side}": a * (1 - b), f"lowerleg.{side}": a * b * (1 - c), f"foot.{side}": a * b * c}
        return weigh

    def foot(self, side):
        toes = self.at[f"toes.{side}"].y

        def weigh(p):
            t = 1 - smooth(toes - 0.04, toes + 0.04, p.y)
            return {f"foot.{side}": 1 - t, f"toes.{side}": t}
        return weigh

    def skirt(self, hold=0.35):
        """Cloth below the belt: follows the leg of its side, the middle both; `hold` stays with the hips."""
        def weigh(p):
            hip, knee = self.at["upperleg.l"].z, self.at["lowerleg.l"].z
            legs = (1 - smooth(hip - 0.45, hip + 0.1, p.z)) * (1 - hold)
            left = smooth(-0.14, 0.14, p.x)
            low = (1 - smooth(knee - 0.25, knee + 0.15, p.z)) * 0.7
            out = self.torso(p)
            out = {bone: w * (1 - legs) for bone, w in out.items()}
            for side, share in (("l", left), ("r", 1 - left)):
                out[f"upperleg.{side}"] = legs * share * (1 - low)
                out[f"lowerleg.{side}"] = legs * share * low
            return out
        return weigh

    # --- shapes; every one is closed ---

    def add(self, points, faces, material, weigh):
        start = len(self.points)
        for p in points:
            self.points.append(Vector(p))
            self.weights.append({b: w for b, w in weigh(Vector(p)).items() if w > 0.01})
        for i, face in enumerate(faces):
            self.faces.append([start + v for v in face])
            self.materials.append(material(i) if callable(material) else material)

    def loft(self, rings, material, weigh, sides=10, u=X, v=-Y, thick=0.0, frame=None, bands=None):
        """A skin over rings. A ring: (centre, width, depth) and optionally a dict with `p` (2 = ellipse, 4 = boxy),
        `arc` (first and last angle in degrees, 0 = front, 90 = +X) for an open shell of `thick`, `wave` (height, count)
        for folds, `turn`. `bands`: material by ring, or a function (ring, angle in degrees)."""
        points, faces, names = [], [], []
        open_shell = any(len(r) > 3 and "arc" in r[3] for r in rings)
        count = sides + 1 if open_shell else sides
        layers = 2 if open_shell else 1
        angles = []
        for layer in range(layers):
            for ring in rings:
                centre, wide, deep = Vector(ring[0]), ring[1], ring[2]
                more = ring[3] if len(ring) > 3 else {}
                first, last = more.get("arc", (0, 360))
                row = []
                for i in range(count):
                    t = math.radians(first + (last - first) * i / sides)
                    row.append(math.degrees(t))
                    s, c = math.sin(t), math.cos(t)
                    power = 2 / more.get("p", 2)
                    s = math.copysign(abs(s) ** power, s)
                    c = math.copysign(abs(c) ** power, c)
                    high, waves = more.get("wave", (0, 0))
                    swell = 1 + high * math.cos(t * waves)
                    a, b = max(0.001, wide - thick * layer), max(0.001, deep - thick * layer)
                    points.append(centre + u * (a * s * swell) + v * (b * c * swell))
                angles.append(row)

        def name(ring, i):
            middle = (angles[ring][i] + angles[ring][i + 1 if i + 1 < count else i]) / 2
            if bands is None:
                return material
            return (bands(ring, middle) if callable(bands) else bands[ring]) or material

        size = count * len(rings)
        for layer in range(layers):
            for ring in range(len(rings) - 1):
                for i in range(sides):
                    j = (i + 1) % count
                    a, b = layer * size + ring * count, layer * size + (ring + 1) * count
                    faces.append([a + i, a + j, b + j, b + i])
                    names.append(name(ring, i))
        last = (len(rings) - 1) * count
        if open_shell:
            for ring in range(len(rings) - 1):
                for i in (0, count - 1):
                    a, b = ring * count + i, (ring + 1) * count + i
                    faces.append([a, b, b + size, a + size])
                    names.append(name(ring, min(i, sides - 1)))
            for start, ring in ((0, 0), (last, len(rings) - 2)):
                for i in range(sides):
                    faces.append([start + i, start + i + 1, start + i + 1 + size, start + i + size])
                    names.append(name(ring, i))
        else:
            for start, ring in ((0, 0), (last, len(rings) - 2)):
                faces.append([start + i for i in range(count)])
                names.append(name(ring, 0) if not callable(bands) else material)
        if frame is not None:
            points = [frame @ p for p in points]
        self.add(points, faces, lambda i: names[i], weigh)

    def ball(self, centre, size, material, weigh, sides=8, rings=5, frame=None):
        centre, size = Vector(centre), Vector(size)
        rows = []
        for i in range(rings + 1):
            t = math.pi * i / rings
            r = max(0.02, math.sin(t))
            rows.append((centre + Z * (-math.cos(t) * size.z), size.x * r, size.y * r))
        self.loft(rows, material, weigh, sides=sides, frame=frame)

    def box(self, centre, size, material, weigh, frame=None, taper=(1, 1)):
        """`size` is the full width, depth and height; `taper` narrows the top in width and depth."""
        c, s = Vector(centre), Vector(size) / 2
        points = []
        for z in (-1, 1):
            tx, ty = taper if z > 0 else (1, 1)
            for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                points.append(c + Vector((x * s.x * tx, y * s.y * ty, z * s.z)))
        if frame is not None:
            points = [frame @ p for p in points]
        self.add(points, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], material, weigh)

    def plate(self, outline, thick, material, weigh, frame, bulge=0.0, rim=None):
        """A flat piece from its outline in the frame's x and y, `thick` along z; `bulge` lifts the middle of its face."""
        n = len(outline)
        middle = sum((Vector((*p, 0)) for p in outline), Vector()) / n
        back = [Vector((x, y, -thick / 2)) for x, y in outline]
        front = [Vector((x, y, thick / 2)) for x, y in outline]
        inner = [middle + (p - middle) * 0.86 for p in front]
        for p in inner:
            p.z = thick / 2 + bulge * 0.55
        points = back + front + inner + [middle + Z * (thick / 2 + bulge)]
        faces = [list(range(n))]
        names = [material]
        for i in range(n):
            j = (i + 1) % n
            faces += [[i, j, n + j, n + i], [n + i, n + j, 2 * n + j, 2 * n + i], [2 * n + i, 2 * n + j, 3 * n]]
            names += [rim or material, rim or material, material]
        self.add([frame @ p for p in points], faces, lambda i: names[i], weigh)

    # --- finish ---

    def mesh(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([p * SCALE for p in self.points], [], self.faces)
        names = sorted(set(self.materials))
        for spec in names:
            mesh.materials.append(paint_material(spec))
        for polygon, spec in zip(mesh.polygons, self.materials):
            polygon.material_index = names.index(spec)
        work = bmesh.new()
        work.from_mesh(mesh)
        bmesh.ops.dissolve_degenerate(work, dist=1e-6, edges=work.edges)
        bmesh.ops.recalc_face_normals(work, faces=work.faces)
        work.to_mesh(mesh)
        work.free()
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=math.radians(48))
        body = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(body)
        return body

    def bind(self, body, rig):
        groups = {}
        # dissolve_degenerate may drop points, so go by place
        from mathutils.kdtree import KDTree
        tree = KDTree(len(self.points))
        for i, p in enumerate(self.points):
            tree.insert(p * SCALE, i)
        tree.balance()
        for vertex in body.data.vertices:
            weights = self.weights[tree.find(vertex.co)[1]]
            best = sorted(weights.items(), key=lambda item: -item[1])[:4]
            total = sum(w for _, w in best)
            for bone, w in best:
                if bone not in groups:
                    groups[bone] = body.vertex_groups.new(name=bone)
                groups[bone].add([vertex.index], w / total, "REPLACE")
        body.parent = rig
        body.modifiers.new("Rig", "ARMATURE").object = rig


def _linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _parse(spec):
    color, _, pattern = spec.partition(":")
    color, *shades = color.split("*")
    return color, math.prod(float(shade) for shade in shades), pattern or "plain"


# Pattern: how strong its grain is, the grain's scale along x, y and z, how much edges are worn bright.
PATTERNS = {
    "plain": (0.2, (14, 14, 14), 0.0), "cloth": (0.75, (34, 34, 5), 0.25), "leather": (0.85, (26, 26, 20), 0.45),
    "metal": (0.6, (16, 16, 30), 0.7), "mail": (1.7, (75, 75, 75), 0.05), "hair": (1.2, (50, 50, 6), 0.1),
    "fur": (1.5, (46, 46, 14), 0.05), "wood": (1.0, (50, 5, 50), 0.3), "skin": (0.2, (12, 12, 12), 0.0),
}


def paint_material(spec):
    """The painted look of one color, baked into the person's texture afterwards: grain, shade in the corners, worn edges."""
    if spec in bpy.data.materials:
        return bpy.data.materials[spec]
    material = bpy.data.materials.new(spec)
    color, shade, pattern = _parse(spec)
    glows = color.startswith("@")
    rgb = [_linear(c * shade) for c in COLORS[color.removeprefix("@")]]
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    new, link = tree.nodes.new, tree.links.new

    def math_node(kind, a, b):
        node = new("ShaderNodeMath")
        node.operation = kind
        for socket, value in zip(node.inputs, (a, b)):
            if isinstance(value, (int, float)):
                socket.default_value = value
            else:
                link(value, socket)
        return node.outputs[0]

    output = new("ShaderNodeOutputMaterial")
    emission = new("ShaderNodeEmission")
    link(emission.outputs[0], output.inputs[0])
    if glows:
        emission.inputs[0].default_value = (*rgb, 1)
        return material
    strength, scale, wear = PATTERNS[pattern]
    place = new("ShaderNodeTexCoord").outputs["Object"]
    mapping = new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = [s / SCALE for s in scale]
    link(place, mapping.inputs[0])
    noise = new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 0.5
    noise.inputs["Detail"].default_value = 1.0
    link(mapping.outputs[0], noise.inputs[0])
    grain = math_node("ADD", 0.96, math_node("MULTIPLY", math_node("SUBTRACT", noise.outputs[0], 0.5), strength * 2.2))
    occlusion = new("ShaderNodeAmbientOcclusion")
    occlusion.samples = 8
    occlusion.inputs["Distance"].default_value = 0.3 * SCALE
    dark = math_node("ADD", 0.22, math_node("MULTIPLY", occlusion.outputs["AO"], 0.86))
    split = new("ShaderNodeSeparateXYZ")
    link(place, split.inputs[0])
    dirt = new("ShaderNodeMapRange")
    dirt.inputs["From Max"].default_value = 0.75 * SCALE
    dirt.inputs["To Min"].default_value = 0.6
    link(split.outputs["Z"], dirt.inputs[0])
    value = math_node("MULTIPLY", math_node("MULTIPLY", grain, dark), dirt.outputs[0])
    if wear:
        bevel = new("ShaderNodeBevel")
        bevel.samples = 4
        bevel.inputs["Radius"].default_value = 0.022 * SCALE
        geometry = new("ShaderNodeNewGeometry")
        dot = new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        link(bevel.outputs[0], dot.inputs[0])
        link(geometry.outputs["Normal"], dot.inputs[1])
        edge = math_node("MINIMUM", math_node("MULTIPLY", math_node("SUBTRACT", 1.0, dot.outputs["Value"]), 6.0), 1.0)
        value = math_node("MULTIPLY", value, math_node("ADD", 1.0, math_node("MULTIPLY", edge, wear)))
    scaled = new("ShaderNodeVectorMath")
    scaled.operation = "SCALE"
    scaled.inputs[0].default_value = rgb
    link(value, scaled.inputs["Scale"])
    link(scaled.outputs[0], emission.inputs[0])
    return material


def bake(body, name):
    """Unwraps the body and paints it into one small picture; only that and the glowing colors are left as materials."""
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.004, area_weight=0.3)
    bpy.ops.object.mode_set(mode="OBJECT")
    picture = bpy.data.images.new(name, TEXTURE, TEXTURE)
    slots = list(body.data.materials)
    for material in slots:
        node = material.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = picture
        material.node_tree.nodes.active = node
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 12
    scene.cycles.use_denoising = False
    bpy.ops.object.bake(type="EMIT", margin=3, use_clear=True)
    picture.pack()

    painted = _final(f"{name}_painted", picture=picture)
    kept, index = [painted], {}
    for i, material in enumerate(slots):
        if material.name.startswith("@"):
            shown = material.name.removeprefix("@")
            kept.append(_final(f"glow_{shown}", color=COLORS[shown]))
            index[i] = len(kept) - 1
        else:
            index[i] = 0
    chosen = [index[p.material_index] for p in body.data.polygons]
    body.data.materials.clear()
    for material in kept:
        body.data.materials.append(material)
    for polygon, i in zip(body.data.polygons, chosen):
        polygon.material_index = i
    for material in slots:
        bpy.data.materials.remove(material)


def _final(name, picture=None, color=None):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value = 1.0
    if picture is not None:
        node = material.node_tree.nodes.new("ShaderNodeTexImage")
        node.image, node.interpolation = picture, "Closest"
        node.location = (-300, 300)
        material.node_tree.links.new(node.outputs[0], shader.inputs["Base Color"])
    else:
        shader.inputs["Base Color"].default_value = (*(_linear(c) for c in color), 1)
    return material


def export(path):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_yup=True, export_apply=False,
                              export_animation_mode="ACTIONS", export_force_sampling=True, export_optimize_animation_size=True,
                              export_def_bones=False, export_skins=True, export_image_format="AUTO")
