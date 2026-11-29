"""CH01(2026-11-28 사용자가 올린 리깅된 기본 몸 climber_base.glb + 머리카락 hair_short.glb) → build_tripo_rig.py 입력 원본.
실행: blender -b --python art_source/character/ch01/prep_ch01.py
1. 몸(T자, 바닥 원점, 앞 +Y, 게임과 같은 m 단위)의 뼈대 변형을 떼고 묶인 자세(T자) 그대로 둔다. 머리카락(머리 뼈 기준 좌표)은 z +1.462(머리 뼈 높이)로 올려 붙인다.
2. 재질 다섯(피부 그림·얼굴 그림·머리카락 갈색 셋)을 새 UV 한 장(TEX)에 굽는다(Cycles, 색만).
3. 앞 +X로 돌리고(Z −90°) 키 1.0(발바닥 0)으로 줄여 ch01_src.glb로 쓴다(Tripo 원본과 같은 꼴).
"""
import bpy, os, math
from mathutils import Vector

D = os.path.dirname(os.path.abspath(__file__))
TEX = 2048
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(D, "climber_base.glb"))
bpy.ops.import_scene.gltf(filepath=os.path.join(D, "hair_short.glb"))
for o in list(bpy.data.objects):
    if o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)
body = bpy.data.objects["Climber_Base"]
hair = bpy.data.objects["Hair_Short_Fringe"]
for m in list(body.modifiers):
    body.modifiers.remove(m)
mw = body.matrix_world.copy()
body.parent = None
body.matrix_world = mw
hair.location.z += 1.462
for o in list(bpy.data.objects):
    if o.type == "ARMATURE":
        bpy.data.objects.remove(o)
# 원래 그림은 원래 UV로 읽게 UV Map 노드를 단다(굽는 대상은 새 UV)
for m in bpy.data.materials:
    if not m.use_nodes:
        continue
    for n in list(m.node_tree.nodes):
        if n.type == "TEX_IMAGE":
            uvn = m.node_tree.nodes.new("ShaderNodeUVMap")
            uvn.uv_map = body.data.uv_layers[0].name
            m.node_tree.links.new(uvn.outputs["UV"], n.inputs["Vector"])
bpy.ops.object.select_all(action="DESELECT")
for o in (body, hair):
    o.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.join()
ob = body
me = ob.data
old_uv = me.uv_layers[0].name
atlas = me.uv_layers.new(name="atlas")
me.uv_layers.active = atlas
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004, correct_aspect=False)  # 피부 그림이 4×512라 비율을 맞추면 UV가 띠로 눌린다
bpy.ops.object.mode_set(mode="OBJECT")
img = bpy.data.images.new("ch01_Color", TEX, TEX)
for m in me.materials:
    t = m.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = img
    for n in m.node_tree.nodes:
        n.select = False
    t.select = True
    m.node_tree.nodes.active = t
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 4
sc.render.bake.use_pass_direct = False
sc.render.bake.use_pass_indirect = False
sc.render.bake.margin = 8
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_clear=True)
mat = bpy.data.materials.new("M_ch01")
mat.use_nodes = True
tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
tn.image = img
mat.node_tree.links.new(tn.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
me.materials.clear()
me.materials.append(mat)
me.uv_layers.remove(me.uv_layers[old_uv])
img.pack()
# 앞 +Y → +X, 키 1.0
ob.rotation_mode = "XYZ"  # glTF로 불러온 물체는 쿼터니언
ob.rotation_euler = (0, 0, math.radians(-90))
bpy.context.view_layer.update()
bpy.ops.object.transform_apply(rotation=True)
zs = [v.co.z for v in me.vertices]
h = max(zs) - min(zs)
ob.location.z = -min(zs)
bpy.ops.object.transform_apply(location=True)
ob.scale = (1 / h,) * 3
bpy.ops.object.transform_apply(scale=True)
print("CH01 height(m)", round(h, 4), "tris", sum(len(p.vertices) - 2 for p in me.polygons))
bpy.ops.export_scene.gltf(filepath=os.path.join(D, "ch01_src.glb"), export_format="GLB", use_selection=False)
