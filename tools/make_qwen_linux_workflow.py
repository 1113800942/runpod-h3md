"""Make the Linux (Runpod) edition of the user's Qwen Image 2.1 AIO workflow (EP07 / Civitai v1.0).

Changes (user decision 2026-11-28 16:57):
  * TE-Speed-VOSR2 (Windows-only) -> official ComfyUI-VOSR2 (VOSR2ModelLoader + VOSR2Upscale), same settings
  * TE-Speed-SeedVR2 (Windows-only) -> official SeedVR2 (DiT loader + VAE loader + VideoUpscaler), still bypassed
  * TE_text_display (bypassed) removed; FancyTimerNode (CRT-Nodes, heavy deps) removed
  * outfit / pose gallery nodes (wangweihong costume-gallery, pose-gallery) -> ComfyUI-PoseAtlas loaders
    (user 2026-11-28 17:23), same place, same targets, still bypassed
  * main UNet unchanged (UC BF16 safetensors; the 2-step LoRA is tuned on it)
Everything else is left exactly as it was.
"""
import copy
import json
import sys

SRC, OUT, VOSR_EX, SEED_EX, ATLAS_EX = sys.argv[1:6]
d = json.load(open(SRC))
nodes = {n["id"]: n for n in d["nodes"]}


def link_rows():
    return d["links"]


def drop_links(ids):
    d["links"] = [l for l in d["links"] if l[0] not in ids]


def set_link(lid, frm, fslot, to, tslot, typ):
    for l in d["links"]:
        if l[0] == lid:
            l[1:6] = [frm, fslot, to, tslot, typ]
            return
    d["links"].append([lid, frm, fslot, to, tslot, typ])


def new_link_id():
    d["last_link_id"] += 1
    return d["last_link_id"]


def new_node_id():
    d["last_node_id"] += 1
    return d["last_node_id"]


def template(example_file, typ):
    ex = json.load(open(example_file))
    for n in ex["nodes"]:
        if n["type"] == typ:
            t = copy.deepcopy(n)
            for i in t.get("inputs", []):
                i["link"] = None
            for o in t.get("outputs", []):
                o["links"] = []
            return t
    raise KeyError(typ)


def place(t, nid, like, mode=None, pos=None):
    t["id"] = nid
    t["pos"] = list(pos or like["pos"])
    t["mode"] = like.get("mode", 0) if mode is None else mode
    t["order"] = like.get("order", 0)
    t.pop("color", None); t.pop("bgcolor", None)
    return t


def inp(n, name):
    for k, i in enumerate(n["inputs"]):
        if i["name"] == name:
            return k, i
    raise KeyError((n["type"], name))


def remove_node(nid):
    n = nodes.pop(nid)
    ids = set()
    for i in n.get("inputs", []):
        if i.get("link") is not None:
            ids.add(i["link"])
    for o in n.get("outputs", []):
        ids.update(o.get("links") or [])
    drop_links(ids)
    d["nodes"] = [x for x in d["nodes"] if x["id"] != nid]
    return n


# ---- 1. timer and text display: gone
for nid, typ in ((492, "FancyTimerNode"), (699, "TE_text_display")):
    assert nodes[nid]["type"] == typ
    remove_node(nid)

# ---- 2. VOSR2: TE loader 695 + settings 697 + image 698 -> official loader + upscale
te_loader, te_set, te_img = nodes[695], nodes[697], nodes[698]
assert (te_loader["type"], te_set["type"], te_img["type"]) == ("TESpeedVOSR2Loader", "TESpeedVOSR2Settings", "TESpeedVOSR2Image")
src_link = te_img["inputs"][1]["link"]          # image in (from Brightness & Contrast)
out_links = list(te_img["outputs"][0]["links"])  # image out (to SeedVR2)
mode = te_img.get("mode", 0)
for nid in (695, 697, 698):
    remove_node(nid)

vl = place(template(VOSR_EX, "VOSR2ModelLoader"), 695, te_loader, mode)
vl["widgets_values"] = ["VOSR2", "default"]
vu = place(template(VOSR_EX, "VOSR2Upscale"), 698, te_img, mode)
# TE settings: speed, tile 512 / 32, VAE tile 1024 / 32, colour wavelet; TE image: scale 1 (restore at size)
vu["widgets_values"] = [1, 42, "fixed", "wavelet", 512, 32, 1024, 32]
d["nodes"] += [vl, vu]
nodes.update({695: vl, 698: vu})

lid = new_link_id()
set_link(lid, 695, 0, 698, inp(vu, "model")[0], "VOSR2_MODEL")
vl["outputs"][0]["links"] = [lid]
inp(vu, "model")[1]["link"] = lid
k, i = inp(vu, "image")
set_link(src_link, 534, 0, 698, k, "IMAGE"); i["link"] = src_link
nodes[534]["outputs"][0]["links"] = sorted(set(nodes[534]["outputs"][0]["links"] or []) | {src_link})

# ---- 3. SeedVR2: TE loader 711 + integrated 710 -> official DiT loader + VAE loader + upscaler (still bypassed)
te_sl, te_si = nodes[711], nodes[710]
assert (te_sl["type"], te_si["type"]) == ("TESpeedSeedVR2Loader", "TESpeedSeedVR2Integrated")
s_mode = te_si.get("mode", 4)
s_out = list(te_si["outputs"][0]["links"])      # to PreviewImage 497
remove_node(711); remove_node(710)

dit = place(template(SEED_EX, "SeedVR2LoadDiTModel"), 711, te_sl, s_mode)
dit["widgets_values"] = ["seedvr2_ema_3b_fp16.safetensors", "cuda:0", 0, False, "cpu", False, "sdpa"]
vae_id = new_node_id()
vae = place(template(SEED_EX, "SeedVR2LoadVAEModel"), vae_id, te_sl, s_mode,
            pos=[te_sl["pos"][0], te_sl["pos"][1] + 260])
vae["widgets_values"] = ["ema_vae_fp16.safetensors", "cuda:0", True, 1024, 128, True, 1024, 128, "false", "cpu", False]
up = place(template(SEED_EX, "SeedVR2VideoUpscaler"), 710, te_si, s_mode)
# TE: resolution 2160, colour correction lab, batch 1
up["widgets_values"] = [42, "fixed", 2160, 4096, 1, False, "lab", 0, 0, 0, 0, "cpu", False]
d["nodes"] += [dit, vae, up]
nodes.update({711: dit, vae_id: vae, 710: up})

# VOSR2 out -> SeedVR2 image in (reuse the old link ids)
k, i = inp(up, "image")
for l in out_links:
    set_link(l, 698, 0, 710, k, "IMAGE")
i["link"] = out_links[0]
vu["outputs"][0]["links"] = out_links
for name, src, typ in (("dit", dit, "SEEDVR2_DIT"), ("vae", vae, "SEEDVR2_VAE")):
    lid = new_link_id()
    k, i = inp(up, name)
    set_link(lid, src["id"], 0, 710, k, typ)
    i["link"] = lid
    src["outputs"][0]["links"] = [lid]
for l in s_out:
    set_link(l, 710, 0, 497, 0, "IMAGE")
up["outputs"][0]["links"] = s_out

# ---- 3b. galleries -> PoseAtlas (costume 702, pose 703)
for gid, typ, coll, item in ((702, "CostumeGallery", "服饰", "[服饰] 夏 / SUM-0038 连衣裙・藏青"),
                             (703, "PoseGallery", "姿势", "[标准全身] 站姿 / P019 站立・双臂上举伸展 / 正面")):
    g = nodes.get(gid)
    if g is None or g["type"] != typ:      # the author's newer copy already uses one PoseAtlas node
        continue
    outs = list(g["outputs"][0]["links"] or [])
    targets = [(l[0], l[3], l[4]) for l in d["links"] if l[0] in outs]
    gmode, gpos = g.get("mode", 4), g["pos"]
    remove_node(gid)
    a = place(template(ATLAS_EX, "PoseAtlasLoader"), gid, g, gmode, pos=gpos)
    a["widgets_values"] = [coll, item, "线稿", False]
    a["outputs"][0]["links"] = [t[0] for t in targets]
    d["nodes"].append(a); nodes[gid] = a
    for lid, to, slot in targets:
        set_link(lid, gid, 0, to, slot, "IMAGE")
        nodes[to]["inputs"][slot]["link"] = lid

# ---- 4. main UNet stays the author's UC BF16 safetensors (the template converts it from the public BF16 GGUF)
assert nodes[680]["widgets_values"][0] == "qwen-image-2.1-UC-BF16_bf16.safetensors"

# ---- check: every link has both ends and the ends point back to it
ids = {n["id"]: n for n in d["nodes"]}
for l in d["links"]:
    lid, a, asl, b, bsl, typ = l[:6]
    assert a in ids and b in ids, l
    assert lid in (ids[a]["outputs"][asl].get("links") or []), ("out", l, ids[a]["type"])
    assert ids[b]["inputs"][bsl].get("link") == lid, ("in", l, ids[b]["type"])
for n in d["nodes"]:
    for k, i in enumerate(n.get("inputs", [])):
        if i.get("link") is not None:
            assert any(l[0] == i["link"] for l in d["links"]), (n["type"], i["name"])
bad = [n["type"] for n in d["nodes"] if n["type"].startswith(("TE", "Fancy")) or n["type"] in ("CostumeGallery", "PoseGallery")]
assert not bad, bad
json.dump(d, open(OUT, "w"), ensure_ascii=False, indent=2)
print("ok", len(d["nodes"]), "nodes", len(d["links"]), "links")
