#!/usr/bin/env python3
"""Download the CC0 Poly Haven textures and models used by the showcase scene.

Usage: python3 tools/fetch_polyhaven.py            (run from the project root)

Files land in assets/polyhaven/{textures,models}/<asset>/. Everything on
polyhaven.com is CC0 (public domain). Existing files are skipped.
"""
import json
import os
import subprocess
import sys

API = "https://api.polyhaven.com"
UA = "godot-scene-builder/0.1"
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "polyhaven")

# name -> resolution
TEXTURES = {
    "concrete_floor_worn_001": "2k",
    "metal_plate": "2k",
    "metal_plate_02": "2k",
    "painted_concrete": "2k",
    "rusty_metal_02": "1k",
    "rusty_painted_metal": "1k",
    "green_metal_rust": "1k",
    "painted_metal_shutter": "1k",
    "concrete_wall_008": "1k",
    "dirty_concrete": "1k",
    "rough_linen": "1k",
    "brown_leather": "1k",
}
TEXTURE_MAPS = ["Diffuse", "nor_gl", "arm"]

MODELS = [
    "modular_industrial_pipes_01", "modular_airduct_rectangular_01", "rollershutter_door",
    "utility_box_01", "utility_box_02", "power_box_01", "security_camera_01", "fire_alarm",
    "korean_fire_extinguisher_01", "old_military_crate", "metal_tool_chest",
    "industrial_storage_cart", "hand_truck", "trashbag", "cardboard_box_01", "plastic_crate_01",
    "propane_tank", "WetFloorSign_01", "caged_hanging_light", "barrel_03", "old_tyre",
    "metal_jerrycan", "cement_bag", "industrial_pastic_container", "korean_public_payphone_01",
    "concrete_road_barrier", "portable_generator",
]
MODEL_RES = "1k"


def curl(url, dest=None):
    cmd = ["curl", "-sS", "-L", "--fail", "-m", "300", "-A", UA, url]
    if dest:
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        cmd += ["-o", dest + ".part"]
        subprocess.run(cmd, check=True)
        os.replace(dest + ".part", dest)
        return None
    return subprocess.run(cmd, check=True, capture_output=True).stdout


def files(asset):
    return json.loads(curl(f"{API}/files/{asset}"))


def get(url, dest):
    if os.path.exists(dest) and os.path.getsize(dest) > 0:
        return
    curl(url, dest)
    print("  ", os.path.relpath(dest, ROOT), os.path.getsize(dest) // 1024, "KB", flush=True)


def fetch_texture(name, res):
    info = files(name)
    for m in TEXTURE_MAPS:
        if m not in info:
            print("   (no %s map for %s)" % (m, name))
            continue
        entry = info[m].get(res) or info[m]["1k"]
        fmt = "jpg" if "jpg" in entry else sorted(entry.keys())[0]
        short = {"Diffuse": "diff", "nor_gl": "nor", "arm": "arm"}[m]
        get(entry[fmt]["url"], os.path.join(ROOT, "textures", name, f"{name}_{short}.{fmt}"))


def fetch_model(name):
    info = files(name)
    g = info["gltf"].get(MODEL_RES) or info["gltf"]["1k"]
    g = g["gltf"]
    base = os.path.join(ROOT, "models", name)
    get(g["url"], os.path.join(base, f"{name}.gltf"))
    for rel, inc in g.get("include", {}).items():
        get(inc["url"], os.path.join(base, rel))


def main():
    only = set(sys.argv[1:])
    for name, res in TEXTURES.items():
        if only and name not in only:
            continue
        print("texture", name, flush=True)
        fetch_texture(name, res)
    for name in MODELS:
        if only and name not in only:
            continue
        print("model", name, flush=True)
        try:
            fetch_model(name)
        except Exception as e:  # keep going; one missing prop is not fatal
            print("   FAILED:", e)


if __name__ == "__main__":
    main()
