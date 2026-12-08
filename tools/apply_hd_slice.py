#!/usr/bin/env python3
"""Batch 9: copy Squid's 2x slice (/workspace/assets-incoming/riven-2x, read only) into assets/hd/ of the codex.
Mapping: foes/<id>/ -> assets/hd/enemies/<id>/, townsfolk/<id>/ -> assets/hd/npc/<id>/, hero/layers/ -> assets/hd/player/layers/,
tiles/ -> assets/hd/tiles/, bg/ -> assets/hd/bg/, ui/ -> assets/hd/ui/. Only .png files whose 1x twin exists and is exactly half
the size are copied (json meta stays 1x; palettes are shared and must match). Refuses the live repo on master.
Usage: apply_hd_slice.py <codex> [--dry]"""
import os, re, shutil, subprocess, sys
from PIL import Image
SRC = "/workspace/assets-incoming/riven-2x"
MAP = [("foes/", "enemies/"), ("townsfolk/", "npc/"), ("hero/layers/", "player/layers/"), ("bg/", "bg/"), ("hud/ui/", "ui/"),
       ("hud/icons/", "icons/"), ("hud/cards/", "cards/"),
       ("armor/hero/layers/", "player/layers/"), ("bosses/", "boss/"), ("minions/", "minions/"),
       ("furniture/", ""), ("icons/", "icons/"), ("hud/hd/", ""), ("pets/", "pets/"), ("mounts/", "mounts/"),
       ("tiles/riven_tiles_64", "tiles/riven_tiles_32"), ("tiles/palefen_64", "tiles/palefen_32")]
# full-layout biome sheets (NOTES-tiles-bg): riven_tiles_64[_n] / palefen_64[_n] are the live layout x2. The packed
# per-biome review sheets (riven_tiles_64_<biome>) are not installed.
PACKED = re.compile(r"^tiles/riven_tiles_64_[a-z]+(_n)?\.png$")
# Batch 9 full: the new drop folders are only read once their NOTES file has landed (files may still be being written).
GATE = {"icons/": "NOTES-hero-npc-hud.md", "hud/hd/": "NOTES-hero-npc-hud.md","armor/": "NOTES-armor.md", "bosses/": "NOTES-foes-bosses.md", "minions/": "NOTES-minions-pets-mounts-furniture.md",
        "pets/": "NOTES-minions-pets-mounts-furniture.md", "mounts/": "NOTES-minions-pets-mounts-furniture.md",
        "furniture/": "NOTES-minions-pets-mounts-furniture.md"}
def no_twin_ok(rel):
    """2x-only art: new Pale Fen backdrop, pets / mounts (the live game draws rects), the HUD slot frames."""
    return rel in NO_TWIN_OK or re.match(r"^bg/palefen_(far|mid|near)\.png$", rel) or rel.startswith(("pets/", "mounts/"))
def gated(rel):
    for pre, notes in GATE.items():
        if rel.startswith(pre) and not any(os.path.exists(os.path.join(d, notes)) for d in (SRC, os.path.join(SRC, pre))):
            return True
    if rel.startswith("hud/not-shipped/"):
        return True
    return "/_tools/" in "/" + rel or "/_previews/" in "/" + rel or "/tools/" in "/" + rel
import re, json
def half_names(rel):
    """Squid names 2x HUD files with doubled sizes (hud_hp_frame_208x16): map back to the 1x name (hud_hp_frame_104x8)."""
    if not rel.startswith("hud/ui/"):
        return rel
    d, f = os.path.split(rel)
    f = re.sub(r"(\d+)", lambda m: str(int(m.group(1)) // 2) if int(m.group(1)) % 2 == 0 else m.group(1), f)
    return os.path.join(d, f)
# Squid's HUD placement (06:36 CST): the 24 px coin is the 2x of gulth/hud/hud_gulth_12; the 80 px slot frames replace
# the code-drawn hotbar rings (no 1x twin).
EXTRA = {"hud/ui/hud_gulth_24.png": "gulth/hud/hud_gulth_12.png"}
NO_TWIN_OK = {"hud/ui/hud_slot_80_normal.png", "hud/ui/hud_slot_80_selected.png"}
squid = []
codex = sys.argv[1]; dry = "--dry" in sys.argv
br = subprocess.run(["git", "-C", codex, "rev-parse", "--abbrev-ref", "HEAD"], capture_output=True, text=True).stdout.strip()
if br != "hd-preview":
    sys.exit(f"refusing: {codex} is on '{br}', not hd-preview")
copied, skipped = 0, []
for root, _, files in os.walk(SRC):
    rel_dir = os.path.relpath(root, SRC)
    if rel_dir.startswith("tools"):
        continue
    for f in files:
        rel = os.path.join(rel_dir, f)
        if rel.startswith(("pets/", "mounts/")) and f.endswith(".json") and not gated(rel):   # 1x-unit meta for the 2x-only art
            dst = os.path.join(codex, "assets", "hd", rel)
            if not dry:
                os.makedirs(os.path.dirname(dst), exist_ok=True); shutil.copyfile(os.path.join(SRC, rel), dst)
            continue
        if not f.endswith(".png") or rel.startswith(("previews/", "PALETTE")) or "/previews/" in rel or gated(rel):
            continue
        if rel.startswith("tiles/") and (PACKED.match(rel) or not rel.startswith(("tiles/riven_tiles_64", "tiles/palefen_64"))):
            continue
        tgt = None
        rel2 = half_names(rel)
        for a, b in MAP:
            if rel2.startswith(a):
                tgt = b + rel2[len(a):]
        if tgt is None:
            continue
        tgt = EXTRA.get(rel, tgt)
        one = os.path.join(codex, "assets", tgt)
        if no_twin_ok(rel):   # 2x-only art the engine draws in place of code (Squid's HUD placement notes)
            dst = os.path.join(codex, "assets", "hd", tgt)
            if not dry:
                os.makedirs(os.path.dirname(dst), exist_ok=True); shutil.copyfile(os.path.join(SRC, rel), dst)
            copied += 1; squid.append(tgt); continue
        if not os.path.exists(one):
            skipped.append((rel, "no 1x twin")); continue
        try:
            a, b = Image.open(os.path.join(SRC, rel)).size, Image.open(one).size
        except Exception as e:   # still being written
            skipped.append((rel, f"unreadable {e}")); continue
        if a != (b[0] * 2, b[1] * 2):
            skipped.append((rel, f"{a} is not 2x {b}")); continue
        dst = os.path.join(codex, "assets", "hd", tgt)
        if not dry:
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copyfile(os.path.join(SRC, rel), dst)
        copied += 1; squid.append(tgt)
# Tiles: Squid packs the 97 forest-family cells into a new 8x13 atlas with live_atlas_coords. The engine keeps the live
# layout, so the 2x terrain sheet = the 1x sheet upscaled 2x nearest, with each of Squid's cells pasted at 2 * live coords.
tj = os.path.join(SRC, "tiles/riven_tiles_64_ashwood.json")
if os.path.exists(tj) and not os.path.exists(os.path.join(SRC, "tiles/riven_tiles_64.png")):
    meta = json.load(open(tj))
    T2 = int(meta["tile_size"])
    for suf in ["", "_n"]:
        one = os.path.join(codex, f"assets/tiles/riven_tiles_32{suf}.png")
        two = os.path.join(SRC, f"tiles/riven_tiles_64_ashwood{suf}.png")
        if not (os.path.exists(one) and os.path.exists(two)):
            skipped.append((f"tiles{suf}", "missing")); continue
        base = Image.open(one).convert("RGBA")
        red = os.path.join(codex, f"assets/hd/tiles/riven_tiles_32{suf}.png")   # tools/redraw2x.py output when present
        big = Image.open(red).convert("RGBA") if os.path.exists(red) else base.resize((base.width * 2, base.height * 2), Image.NEAREST)
        if big.size != (base.width * 2, base.height * 2):
            big = base.resize((base.width * 2, base.height * 2), Image.NEAREST)
        sq = Image.open(two).convert("RGBA")
        for t in meta["tiles"]:
            ax, ay = t["atlas_coords"]; lx, ly = t["live_atlas_coords"]
            cell = sq.crop((ax * T2, ay * T2, ax * T2 + T2, ay * T2 + T2))
            big.paste(cell, (lx * T2, ly * T2))
        dst = os.path.join(codex, f"assets/hd/tiles/riven_tiles_32{suf}.png")
        if not dry:
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            big.save(dst)
        copied += 1
    print(f"tiles: {len(meta['tiles'])} cells remapped into the live layout at 2x")
# 2x palettes (index 0 = the shared ink #120c18): hero swatch groups + gear items (hero/palettes/palette_patch_2x.json)
# + the armor worker's per-piece swatches (armor/hero/palettes/gear/<set>_<part>.png, keyed by overlay variant).
pal = {"groups": {}, "gear": {}, "variants": {}}
pp = os.path.join(SRC, "hero/palettes/palette_patch_2x.json")
if os.path.exists(pp):
    pj = json.load(open(pp))
    pal["groups"] = pj.get("creator_options.palette_groups", {}); pal["gear"] = pj.get("gear.items.palette", {})
for d in ("hero/palettes/gear", "armor/hero/palettes/gear"):
    gd = os.path.join(SRC, d)
    if os.path.isdir(gd) and not gated(d + "/x.png"):
        for f in sorted(os.listdir(gd)):
            if f.endswith(".png"):
                try:
                    px = list(Image.open(os.path.join(gd, f)).convert("RGBA").getdata())
                except Exception:
                    continue
                pal["variants"][f[:-4]] = ["#%02x%02x%02x" % p[:3] for p in px[:4]]
if not dry and (pal["groups"] or pal["variants"]):
    os.makedirs(os.path.join(codex, "assets/hd/player"), exist_ok=True)
    json.dump(pal, open(os.path.join(codex, "assets/hd/player/palettes_2x.json"), "w"), indent=1, sort_keys=True)
# Batch 10: Squid's blend drop (blend/). NOT installed until Dustin approves it (steering 2026-12-08 09:31): only with
# --blend-approved. Then: overlays/overlay_<t>_64[_n] -> assets/hd/tiles/blend/overlay_<t>_32[_n], transitions/
# transitions_<b>_64[_n] -> assets/hd/tiles/blend/transitions_<b>_32[_n], blend_manifest.json -> assets/hd/tiles/blend/
# (the engine prefers it at art scale 2), palette/riven_tiles_64_blend[_n] -> assets/hd/tiles/riven_tiles_32[_n] (the value-
# narrowed base sheet the overlays / transitions are painted against). Copy only.
BL = os.path.join(SRC, "blend")
if "--blend-approved" in sys.argv and os.path.exists(os.path.join(BL, "NOTES-blend.md")):
    pairs = [("blend_manifest.json", "tiles/blend/blend_manifest.json")]
    for sub, pre in (("overlays", "overlay_"), ("transitions", "transitions_")):
        for f in sorted(os.listdir(os.path.join(BL, sub))):
            if f.startswith(pre) and f.endswith(".png"):
                pairs.append((f"{sub}/{f}", "tiles/blend/" + f.replace("_64", "_32")))
    for suf in ("", "_n"):
        pairs.append((f"palette/riven_tiles_64_blend{suf}.png", f"tiles/riven_tiles_32{suf}.png"))
    for a, b in pairs:
        dst = os.path.join(codex, "assets", "hd", b)
        if not dry:
            os.makedirs(os.path.dirname(dst), exist_ok=True); shutil.copyfile(os.path.join(BL, a), dst)
        copied += 1; squid.append(b)
    print(f"blend: {len(pairs)} files (Squid's approved blend drop)")
elif os.path.exists(os.path.join(BL, "NOTES-blend.md")):
    print("blend: Squid's drop present but not approved; placeholders stay (pass --blend-approved after Dustin's OK)")
if not dry:   # tools/redraw2x.py never overwrites these
    open(os.path.join(codex, "assets/hd/SQUID_FILES.txt"), "w").write("\n".join(sorted(set(squid))) + "\n")
# Batch 11: the underground stone family is rebuilt from the OLD 1x cobbles (Dustin prefers their density to Squid's flat
# 2x stone); it overwrites the stone cells pasted above. Then the placeholder blend lips are re-toned from them.
if not dry:
    here = os.path.dirname(os.path.abspath(__file__))
    py = "/workspace/riven-tools-venv/bin/python"
    subprocess.run([py, os.path.join(here, "dense_stone2x.py"), codex], check=True)
    subprocess.run([sys.executable, os.path.join(here, "blend_placeholders.py"), codex], check=True)
print(f"{'would copy' if dry else 'copied'} {copied} files; skipped {len(skipped)}")
for s in skipped[:40]:
    print("  skip", *s)
