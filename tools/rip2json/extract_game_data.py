"""Build comprehensive game/ripped/game_data.json from ripped prefabs, scenes,
and EN/ZH localization tables.
"""

from __future__ import annotations
import os
import json

REPO_ROOT = r"c:\Users\xiaos\Documents\※Game\lets-fishing"
RIP_JSON = os.path.join(REPO_ROOT, "rip", "json")
OUT_PATH = os.path.join(REPO_ROOT, "game", "ripped", "game_data.json")
STRINGS_PATH = r"C:\Users\xiaos\.gemini\antigravity\brain\98fb8230-45e4-436e-a9a5-237da3223c58\scratch\game_strings.json"


def _find_comp(nodes: dict, script_names: tuple[str, ...]) -> dict | None:
    for nd in nodes.values():
        for c in nd.get("components", []):
            if c.get("classID") == 114 and c.get("scriptName") in script_names:
                return c.get("fields", {})
    return None


def _all_item_fields(nodes: dict) -> dict:
    merged = {}
    for nd in nodes.values():
        for c in nd.get("components", []):
            if c.get("classID") == 114:
                f = c.get("fields", {})
                if any(k in f for k in ("_worth", "_price", "_value", "_maxHealth", "_health", "_damage", "_minWeight", "_fullness", "_foodValue", "_isEdible")):
                    merged.update(f)
    return merged


def extract() -> None:
    pf_dir = os.path.join(RIP_JSON, "prefabs")
    pf_idx = json.load(open(os.path.join(pf_dir, "_index.json"), encoding="utf-8"))

    # Load EN/ZH string lookup
    en_to_zh = {}
    if os.path.isfile(STRINGS_PATH):
        st = json.load(open(STRINGS_PATH, encoding="utf-8"))
        en_tables = st.get("en", {})
        zh_tables = st.get("zh", {})
        for tname, entries in en_tables.items():
            prefix = tname.split("_")[0]
            zh_t = next((v for k, v in zh_tables.items() if k.split("_")[0] == prefix), {})
            for eid, ev in entries.items():
                zv = zh_t.get(eid, "")
                if ev and zv:
                    en_to_zh[ev.strip().lower()] = zv.strip()

    player_data = {}
    creatures = {}
    bosses = {}
    purchasables = {}
    weapons = {}
    rods = {}
    npcs_prefabs = {}
    other_prefabs = {}

    for guid, info in pf_idx.items():
        src = info["source"]
        fname = info["file"]
        tscn = "res://ripped/prefabs/" + os.path.splitext(fname)[0] + ".tscn"
        pd = json.load(open(os.path.join(pf_dir, fname), encoding="utf-8"))
        nodes = pd.get("nodes", {})
        name = pd.get("name", "")
        zh = en_to_zh.get(name.strip().lower(), name)

        if name in ("PlayerHolder", "PlayerHolderBackup"):
            pm = _find_comp(nodes, ("PlayerMovement",))
            pv = _find_comp(nodes, ("PlayerVitals",))
            if pm:
                player_data["movement"] = {
                    "walkSpeed": float(pm.get("_walkSpeed", 5.0)),
                    "sprintSpeed": float(pm.get("_sprintSpeed", 7.5)),
                    "jumpForce": float(pm.get("_jumpForce", 9.0)),
                    "prefab": tscn,
                }
            if pv:
                player_data["vitals"] = {
                    "startHealth": int(pv.get("_startHealth", 100)),
                    "startFullness": int(pv.get("_startFullness", 40)),
                    "minFullnessForHealthRegen": float(pv.get("_minFullnessForHealthRegen", 0.8)),
                    "healthGainedPerTick": int(pv.get("_healthGainedPerTickInterval", 10)),
                    "healthLostPerHungerTick": int(pv.get("_healthLostPerHungerTick", 5)),
                    "playerDamageMultiplier": float(pv.get("_playerDamageMultiplier", 0.25)),
                }

        if "/items/creatures/" in src:
            f = _all_item_fields(nodes)
            is_boss = "/bosses/" in src
            entry = {
                "name": name,
                "zh": zh,
                "prefab": tscn,
                "isBoss": is_boss,
                "worth": int(f.get("_worth", f.get("_price", f.get("_value", 150 if is_boss else 25)))),
                "maxHealth": int(f.get("_maxHealth", f.get("_health", 500 if is_boss else 40))),
                "damage": int(f.get("_meleeDamage", f.get("_damage", 25 if is_boss else 8))),
                "minWeight": float(f.get("_minWeight", 1.0)),
                "maxWeight": float(f.get("_maxWeight", 4.0)),
                "fullness": int(f.get("_fullness", f.get("_foodValue", 25))),
                "rarity": int(f.get("_rarity", 3 if is_boss else 0)),
            }
            if is_boss:
                bosses[name] = entry
            creatures[name] = entry

        elif "/items/purchasable/" in src:
            f = _all_item_fields(nodes)
            wp = _find_comp(nodes, ("Weapon", "Bow", "Explosive", "Melee"))
            fr = _find_comp(nodes, ("FishingRod",))
            entry = {
                "name": name,
                "zh": zh,
                "prefab": tscn,
                "price": int(f.get("_price", f.get("_cost", f.get("_value", 50)))),
                "isWeapon": wp is not None,
                "isRod": fr is not None or "rod" in name.lower(),
                "isBait": any(k in name.lower() for k in ("lure", "bait", "worm", "shrimp", "meat", "chum", "sardine", "blood")),
            }
            if wp:
                entry.update({
                    "damage": int(wp.get("_damage", wp.get("_bulletDamage", 30))),
                    "fireRate": float(wp.get("_fireRate", wp.get("_timeBetweenShots", wp.get("_attackCooldown", 0.25)))),
                    "magSize": int(wp.get("_magSize", wp.get("_maxAmmo", 12))),
                    "reloadTime": float(wp.get("_reloadTime", 1.5)),
                    "range": float(wp.get("_range", wp.get("_maxRange", 120.0))),
                    "pellets": int(wp.get("_pellets", wp.get("_bulletsPerShot", 1))),
                    "automatic": bool(wp.get("_automatic", wp.get("_isAutomatic", False))),
                })
                weapons[name] = entry
            if entry["isRod"]:
                rods[name] = entry
            purchasables[name] = entry

        elif "/npcs/" in src:
            npcs_prefabs[name] = {"name": name, "zh": zh, "prefab": tscn}
        elif "/other/" in src:
            other_prefabs[name] = tscn

    # Extract scene island positions & NPCs from Game.json + Island1..5.json
    islands = {}
    game_sc = json.load(open(os.path.join(RIP_JSON, "scenes", "Game.json"), encoding="utf-8"))
    for idx in range(1, 6):
        sname = f"Island{idx}"
        pos = [0, 0, 0]
        for nd in game_sc["nodes"].values():
            if nd["name"] == f"IslandPositionHolder{idx}":
                pos = nd["localPosition"]
                break
        isc = json.load(open(os.path.join(RIP_JSON, "scenes", f"{sname}.json"), encoding="utf-8"))
        sp_pos = [pos[0], pos[1] + 2.0, pos[2]]
        boat_pos = [pos[0] + 15.0, -0.5, pos[2] - 20.0]
        npcs = []
        slots = []
        for nd in isc["nodes"].values():
            if nd["name"] == "PlayerSpawnPoint":
                sp_pos = [pos[0] + nd["localPosition"][0], pos[1] + nd["localPosition"][1], pos[2] + nd["localPosition"][2]]
            elif nd["name"] == "BoatSpawnPoint":
                boat_pos = [pos[0] + nd["localPosition"][0], pos[1] + nd["localPosition"][1], pos[2] + nd["localPosition"][2]]
            for c in nd["components"]:
                if c.get("classID") == 114 and c.get("scriptName") == "NPC":
                    npcs.append({"name": nd["name"], "pos": [pos[0] + nd["localPosition"][0], pos[1] + nd["localPosition"][1], pos[2] + nd["localPosition"][2]]})
                elif c.get("classID") == 114 and c.get("scriptName") == "SlotMachine":
                    slots.append({"name": nd["name"], "pos": [pos[0] + nd["localPosition"][0], pos[1] + nd["localPosition"][1], pos[2] + nd["localPosition"][2]]})
        islands[sname] = {
            "index": idx,
            "scene": f"res://ripped/scenes/{sname}.tscn",
            "origin": pos,
            "playerSpawn": sp_pos,
            "boatSpawn": boat_pos,
            "npcs": npcs,
            "slotMachines": slots,
        }

    out = {
        "player": player_data,
        "islands": islands,
        "creatures": creatures,
        "bosses": bosses,
        "purchasables": purchasables,
        "weapons": weapons,
        "rods": rods,
        "npcs": npcs_prefabs,
        "other": other_prefabs,
        "audio": _build_audio_index(),
    }
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)
    print(f"game_data.json: creatures={len(creatures)} (bosses={len(bosses)}), purchasables={len(purchasables)}, weapons={len(weapons)}, rods={len(rods)}, npcs={len(npcs_prefabs)}, audio={len(out['audio'])}")


def _build_audio_index() -> dict[str, str]:
    ap = json.load(open(os.path.join(RIP_JSON, "asset_paths.json"), encoding="utf-8"))
    out = {}
    for rel, res in ap.get("byRel", {}).items():
        if res.startswith("res://ripped/audio/"):
            key = os.path.splitext(os.path.basename(rel))[0]
            out[key] = res
    return out


if __name__ == "__main__":
    extract()
