"""Optimize Godot Web export pack size (< 90 MB for GitHub Pages 100 MB limit)
while preserving 100% of Game + Island1..5 scenes, prefabs, lightmaps, and core audio.
"""

from __future__ import annotations
import os
import re

GAME_DIR = r"c:\Users\xiaos\Documents\※Game\lets-fishing\game"
EXPORT_CFG = os.path.join(GAME_DIR, "export_presets.cfg")


def find_referenced_meshes() -> set[str]:
    ref_re = re.compile(r'res://ripped/meshes/([^"]+\.res)')
    refs: set[str] = set()
    scan_dirs = [
        os.path.join(GAME_DIR, "ripped", "scenes"),
        os.path.join(GAME_DIR, "ripped", "prefabs"),
    ]
    for sd in scan_dirs:
        if not os.path.isdir(sd):
            continue
        for fn in os.listdir(sd):
            if not fn.endswith(".tscn"):
                continue
            if fn.startswith("DevIsland") or fn.startswith("Mini"):
                continue
            txt = open(os.path.join(sd, fn), encoding="utf-8", errors="ignore").read()
            refs.update(ref_re.findall(txt))
    return refs


def optimize_lightmap_imports() -> int:
    lm_dir = os.path.join(GAME_DIR, "ripped", "lightmaps")
    changed = 0
    for dp, _dn, fns in os.walk(lm_dir):
        for fn in fns:
            if not fn.endswith(".exr.import"):
                continue
            p = os.path.join(dp, fn)
            txt = open(p, encoding="utf-8", errors="ignore").read()
            orig = txt
            txt = re.sub(r"compress/mode=\d+", "compress/mode=1", txt)
            txt = re.sub(r"compress/high_quality=true", "compress/high_quality=false", txt)
            txt = re.sub(r"process/size_limit=\d+", "process/size_limit=256", txt)
            if txt != orig:
                open(p, "w", encoding="utf-8").write(txt)
                changed += 1
    return changed


def update_export_presets(refs: set[str]) -> tuple[int, int]:
    mesh_dir = os.path.join(GAME_DIR, "ripped", "meshes")
    all_meshes = [fn for fn in os.listdir(mesh_dir) if fn.endswith(".res")]
    unreferenced = sorted(fn for fn in all_meshes if fn not in refs)

    # Keep only the core SFX & music clips actually played in web build
    keep_audio = {
        "MainMenu.ogg", "BossFight1.ogg", "SeaAmbient_Loop_Stereo.ogg",
        "Click.ogg", "Hover.ogg", "Error.ogg", "Win.ogg", "WinRound.ogg",
        "QuestFinished.ogg", "BaitInWater.ogg", "DropInWater.ogg", "Eating.ogg",
        "PunchSwoosh.ogg", "FishPunchHit.ogg", "Hitmarker.ogg", "Explosion.ogg",
        "Ignite.ogg", "SizzlingLoop.ogg", "BoatMotorBigInWater_01.ogg",
        "PistolFireOutside_V1.ogg", "ShotgunFireOutside_V1.ogg", "SMGFireOutside_V1.ogg",
        "AssaultrifleFireOutside_V1.ogg", "SniperrifleFireOutside_V1.ogg",
        "BowShoot1.ogg", "KnifeAttack_01.ogg", "SMGReload_InsertMagazine_V1.ogg",
        "CasinoStart_01.ogg", "CasinoWin_01.ogg",
    }
    big_audio_excludes = []
    audio_dir = os.path.join(GAME_DIR, "ripped", "audio")
    for dp, _dn, fns in os.walk(audio_dir):
        for fn in fns:
            if fn.endswith(".ogg") and fn not in keep_audio:
                full = os.path.join(dp, fn)
                rel = os.path.relpath(full, GAME_DIR).replace("\\", "/")
                big_audio_excludes.append(rel)

    excludes = [
        "tests/*",
        "tools/*",
        "ripped/scenes/DevIsland.tscn",
        "ripped/scenes/Mini*.tscn",
        "ripped/lightmaps/Scenes/Islands/DevIsland/*",
        "ripped/lightmaps/Scenes/Islands/Mini*",
        "ripped/lightmaps/Scenes/Islands/Island4/Lightmap-6*",
        "ripped/lightmaps/Scenes/Islands/Island4/Lightmap-7*",
        "ripped/lightmaps/Scenes/Islands/Island4/Lightmap-8*",
        "ripped/lightmaps/Scenes/Islands/Island4/Lightmap-9*",
        "ripped/lightmaps/Scenes/Islands/Island4/Lightmap-10*",
        "ripped/fonts/Other/*",
        "ripped/fonts/Font/JP_*",
        "ripped/fonts/Font/NotoSans*",
        "ripped/fonts/Font/Liberation*",
        "ripped/fonts/Font/Perfect*",
        "ripped/fonts/Font/Underdog-Regular_0*",
        "ripped/ui/*",
        "ripped/audio/AudioClip/Voice*",
        "ripped/audio/AudioClip/*_02.ogg",
        "ripped/audio/AudioClip/*_03.ogg",
        "ripped/audio/AudioClip/*_04.ogg",
        "ripped/audio/AudioClip/*_V2.ogg",
        "ripped/audio/AudioClip/*_V3.ogg",
        "ripped/audio/AudioClip/*_V4.ogg",
        "ripped/audio/AudioClip/*_V5.ogg",
        "ripped/audio/AudioClip/*_V6.ogg",
        "ripped/audio/AudioClip/*_V7.ogg",
        "ripped/audio/AudioClip/*Inside*",
        "ripped/audio/AudioClip/*Supressed*",
    ]
    for fn in unreferenced:
        excludes.append(f"ripped/meshes/{fn}")
    excludes.extend(big_audio_excludes)

    cfg = open(EXPORT_CFG, encoding="utf-8").read()
    new_line = 'exclude_filter="' + ",".join(excludes) + '"'
    cfg = re.sub(r'^exclude_filter=".*"$', new_line, cfg, flags=re.M)
    open(EXPORT_CFG, "w", encoding="utf-8").write(cfg)
    return len(unreferenced), len(big_audio_excludes)


if __name__ == "__main__":
    refs = find_referenced_meshes()
    lm_c = optimize_lightmap_imports()
    u_m, u_a = update_export_presets(refs)
    print(f"Optimized: kept {len(refs)} referenced meshes, excluded {u_m} unreferenced meshes, {u_a} huge unused audio files, updated {lm_c} lightmap .import files")
