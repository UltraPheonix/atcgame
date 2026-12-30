"""Scanned things (Poly Haven, CC0) for the cab: fewer triangles, two pictures each.
   python3 -I tools/make_cab_scans.py FOLDER_WITH_DOWNLOADS     -> tools/cab_scans.npz (shapes) and assets/cab/*.webp (pictures)
FOLDER/NAME/NAME.gltf is the 1k glTF of a model, see CREDITS.md for the list. tools/make_cab_things.py says where everything stands."""
import json, math, os, re, sys
import numpy as np
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
# key: model, parts to keep, triangles, size of the pictures, turn (degrees about x, y, z of the finished thing)
KEEP = {
    "pachira": ("pachira_aquatica_01", "_d$", 15000, 1024), "pachira2": ("pachira_aquatica_01", "_c$", 11000, 1024), "plant2": ("potted_plant_02", "pot|leaves", 9000, 1024), "calathea": ("calathea_orbifolia_01", "_a$", 5900, 1024), "calathea2": ("calathea_orbifolia_01", "_b$", 3400, 1024),
    "fern": ("fern_02", "_b$", 2400, 1024), "anthurium": ("anthurium_botany_01", "_04_d$", 6000, 1024), "succulent": ("potted_plant_04", "pot|plant|dirt|ground", 3600, 512),
    "cutting": ("wooden_cutting_board", ".", 700, 512), "bowl": ("wooden_bowl_01", ".", 1800, 512), "apple": ("food_apple_01", ".", 500, 256), "lime": ("food_lime_01", ".", 420, 256), "bananas": ("bananas", "bunch", 3000, 512), "banana": ("bananas", "_a$", 700, 512),
    "teapot": ("tea_set_01", "teapot_01$", 2600, 512), "teacup": ("tea_set_01", "cup_small_01$", 1300, 512), "saucer": ("tea_set_01", "saucer_circular_03", 700, 512), "sugar": ("tea_set_01", "sugar_cup_01$", 1300, 512), "plate": ("tea_set_01", "plate_large_circular", 800, 512),
    "jug": ("jug_01", ".", 1700, 512), "croissant": ("croissant", ".", 1000, 512), "cake": ("carrot_cake", ".", 2200, 512), "cleaner": ("multi_cleaner_bottle", ".", 1500, 512), "thermos": ("plastic_thermos", ".", 1700, 512), "thermos2": ("modified_thermos", ".", 2400, 512), "basket": ("wicker_basket_01", ".", 7000, 512),
    "notebook": ("binder_notebook", "binder_notebook$", 1800, 512), "notebook_shut": ("binder_notebook", "closed", 1500, 512), "clipboard": ("clipboard", ".", 1300, 512), "pad_yellow": ("office_notepads", "yellow_pad", 200, 512), "pad_a4": ("office_notepads", "a4_stack", 200, 512), "sticky": ("office_notepads", "sticky_stack", 200, 512), "sheet_a4": ("office_notepads", "a4_a", 200, 512),
    "pencils": ("stationery_supplies", "pencilcup", 700, 512), "pen_blue": ("stationery_supplies", "pen_blue", 400, 512), "pen_red": ("stationery_supplies", "pen_red", 400, 512), "pencil": ("stationery_supplies", "pencil_new_a", 280, 512), "pencil2": ("stationery_supplies", "pencil_used", 300, 512), "eraser": ("stationery_supplies", "eraser", 108, 512), "stapler": ("vintage_stapler", "top|base", 1900, 512),
    "books": ("book_encyclopedia_set_01", "book0[1-7]$", 3200, 512), "books2": ("book_encyclopedia_set_01", "book1[3-7]$", 2400, 512), "binocular": ("vintage_binocular", ".", 4200, 512), "bino2": ("binoculars", ".", 3800, 512), "magnifier": ("magnifying_glass_01", ".", 1200, 512), "spectacles": ("round_spectacles", ".", 1700, 256), "torch": ("pastic_torch_6v", ".", 1600, 512), "signal": ("signal_flashlight", ".", 2200, 512), "compass": ("seadogs_compass", ".", 2600, 512),
    "extinguisher": ("korean_fire_extinguisher_01", ".", 4200, 512), "firstaid": ("medical_box", ".", 2200, 512), "alarm": ("fire_alarm", ".", 1100, 512), "camera1": ("security_camera_01", ".", 2600, 512), "camera2": ("security_camera_02", ".", 2600, 512), "lowtable": ("modern_coffee_table_01", ".", 2600, 1024), "pillow1": ("throw_pillows_01", "pillow01", 1600, 512), "pillow2": ("throw_pillows_01", "pillow02", 1600, 512),
    "armchair": ("modern_arm_chair_01", ".", 6500, 1024), "lounger": ("mid_century_lounge_chair", ".", 6100, 1024), "sofa": ("sofa_02", ".", 2700, 1024), "postcards": ("postcard_set_01", "0[1-9]$|1[0-2]$", 1700, 1024), "radio_set": ("vintage_radio_transceiver", "transceiver$|dial|antenna|microphone|speaker|plug", 8000, 1024), "cassette": ("cassette_player", ".", 1700, 512), "boombox": ("boombox", ".", 3600, 512), "suitcase": ("vintage_suitcase", "_01_", 3200, 512), "suitcase2": ("vintage_suitcase", "_02_", 3000, 512), "duck": ("rubber_duck_toy", ".", 1100, 256),
    "frame": ("standing_picture_frame_01", ".", 900, 512), "bigframe": ("hanging_picture_frame_01", ".", 700, 512), "sidetable": ("side_table_01", ".", 1400, 512), "watch": ("digital_wrist_watch", ".", 1700, 256), "alarmclock": ("alarm_clock_01", ".", 2400, 512), "stool": ("bar_chair_round_01", ".", 3800, 512), "mantel": ("mantel_clock_01", ".", 5000, 512), "horse": ("horse_statue_01", ".", 5200, 512), "wetfloor": ("WetFloorSign_01", ".", 228, 512), "lifejacket": ("life_jacket", ".", 3600, 512), "bin": ("metal_trash_can", "can$|handle_(left|right)$|can_lid$", 4200, 512)}
IMPORT = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/cab/%s"\n\n[params]\n\ncompress/mode=2\ncompress/normal_map=2\nmipmaps/generate=true\ndetect_3d/compress_to=0\n'

def main(src):
    import bpy
    from mathutils import Vector
    from PIL import Image
    out, tone, done = {}, {}, set(); os.makedirs(ROOT + "/assets/cab", exist_ok=True)
    for key, (name, parts, budget, px) in KEEP.items():
        bpy.ops.wm.read_factory_settings(use_empty=True); g = json.load(open(f"{src}/{name}/{name}.gltf")); bpy.ops.import_scene.gltf(filepath=f"{src}/{name}/{name}.gltf"); mats = {}
        for m in g["materials"]:
            p = m.get("pbrMetallicRoughness", {}); f = lambda t: src + "/" + name + "/" + g["images"][g["textures"][t["index"]]["source"]]["uri"] if t else None; mats[m["name"]] = (m.get("alphaMode", "OPAQUE"), f(p.get("baseColorTexture")), f(p.get("metallicRoughnessTexture")), f(m.get("normalTexture")), p.get("baseColorFactor", [1, 1, 1, 1]))
        obs = [o for o in bpy.data.objects if o.type == "MESH" and re.search(parts, o.name.split(".")[0])]; assert obs, key; tri = lambda o: sum(len(p.vertices) - 2 for p in o.data.polygons); glass = lambda n: mats.get(n, mats.get(n.rsplit(".", 1)[0], ("",)))[0] == "BLEND" and "paper" not in n
        total = sum(tri(o) for o in obs if not all(m and glass(m.name) for m in o.data.materials)); k = min(1.0, budget / total); V, UV, F, M, names = [], [], [], [], []; off = 0
        for o in obs:
            if k < .97 and tri(o) > 60: d = o.modifiers.new("d", "DECIMATE"); d.ratio = max(k, 40 / tri(o))
            dg = bpy.context.evaluated_depsgraph_get(); ev = o.evaluated_get(dg); me = ev.to_mesh(); me.calc_loop_triangles(); mw = o.matrix_world; uvl = me.uv_layers.active.data if me.uv_layers.active else None
            co = np.array([mw @ v.co for v in me.vertices]); co = np.stack([co[:, 0], co[:, 2], -co[:, 1]], 1); fl = mw.determinant() < 0; ids = {}
            for t in me.loop_triangles:
                mat = o.data.materials[t.material_index].name if o.data.materials else ""; mat = mat if mat in mats else mat.rsplit(".", 1)[0]
                if glass(mat): continue
                tex = mats.get(mat, ("", None))[1]
                if tex is None: tex = "flat:" + mat
                if tex not in names: names.append(tex)
                f_ = []
                for l in (reversed(t.loops) if fl else t.loops):
                    vi = me.loops[l].vertex_index; uv = tuple(round(c, 5) for c in uvl[l].uv) if uvl else (0, 0); q = (vi, uv)
                    if q not in ids: ids[q] = off + len(ids); V.append(co[vi]); UV.append((uv[0], 1 - uv[1]))
                    f_.append(ids[q])
                F.append(f_); M.append(names.index(tex))
            off += len(ids); ev.to_mesh_clear()
        V = np.array(V, np.float32); lo, hi = V.min(0), V.max(0); V -= np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2], np.float32); tn = []
        for tex in names:
            t = "ph_" + (re.sub(r"_(diff|1k|jpg|png)", "", os.path.splitext(os.path.basename(tex))[0]) if not tex.startswith("flat:") else tex[5:]); tn.append(t)
            if t in done: continue
            done.add(t); m = next(v for n, v in mats.items() if v[1] == tex or "flat:" + n == tex)
            if tex.startswith("flat:"): a = np.zeros((8, 8, 3)) + 255 * np.array(m[4][:3]) ** (1 / 2.2)
            else: a = np.asarray(Image.open(tex).convert("RGB").resize((px, px), Image.LANCZOS), np.float32)
            n = a.shape[0]; al = f"{os.path.dirname(tex)}/{t[3:]}_alpha_1k.jpg"; arm = np.asarray(Image.open(m[2]).convert("RGB").resize((n, n), Image.LANCZOS), np.float32) if m[2] else np.full((n, n, 3), 150, np.float32); one = m[2] and "arm" not in m[2]
            ro = arm[..., 1]; me_ = arm[..., 2] if m[2] and not one else np.zeros((n, n)); no = np.asarray(Image.open(m[3]).convert("RGB").resize((n, n), Image.LANCZOS), np.float32) if m[3] else np.full((n, n, 3), 128, np.float32)
            cut = os.path.exists(al); A = np.asarray(Image.open(al).convert("L").resize((n, n), Image.LANCZOS), np.float32) if cut else np.maximum(ro, 6)
            save = lambda x, suffix, q: (Image.fromarray(np.clip(x, 0, 255).astype(np.uint8), "RGBA" if x.shape[2] == 4 else "RGB").save(f"{ROOT}/assets/cab/{t[3:]}_{suffix}.webp", quality=q, method=6, exact=True), open(f"{ROOT}/assets/cab/{t[3:]}_{suffix}.webp.import", "w").write(IMPORT % f"{t[3:]}_{suffix}.webp"))
            save(np.dstack([a, A]), "a", 88); save(np.dstack([no[..., 0], no[..., 1], me_]), "n", 88); w = A[..., None] / 255 if cut else 1; tone[t] = [round(float((((a / 255) ** 2.2) * w).mean() / np.mean(w)), 3), int(cut)]
        out[key + "|v"] = V; out[key + "|uv"] = np.array(UV, np.float32); out[key + "|f"] = np.array(F, np.int32); out[key + "|m"] = np.array(M, np.int8); out[key + "|t"] = np.array(tn); print(key, len(F), "triangles, size", (hi - lo).round(3).tolist(), tn, flush=True)
    out["tone"] = np.array(json.dumps(tone)); np.savez_compressed(ROOT + "/tools/cab_scans.npz", **out); print(sum(len(v) for k, v in out.items() if k.endswith("|f")), "triangles in all")

if __name__ == "__main__": main(sys.argv[1])
