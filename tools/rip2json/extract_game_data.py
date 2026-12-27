"""Build comprehensive game/ripped/game_data.json from ripped prefabs, scenes,
and EN/ZH localization tables.
"""

from __future__ import annotations
import os
import re
import json

REPO_ROOT = r"c:\Users\xiaos\Documents\※Game\lets-fishing"
RIP_JSON = os.path.join(REPO_ROOT, "rip", "json")
UNITY_ASSETS = os.path.join(REPO_ROOT, "rip", "unity", "ExportedProject", "Assets")
OUT_PATH = os.path.join(REPO_ROOT, "game", "ripped", "game_data.json")
STRINGS_PATH = r"C:\Users\xiaos\.gemini\antigravity\brain\98fb8230-45e4-436e-a9a5-237da3223c58\scratch\game_strings.json"


def _build_meta_guid_map(root_dir: str) -> dict[str, str]:
    out = {}
    for dp, _, fs in os.walk(root_dir):
        for fn in fs:
            if not fn.endswith(".meta"):
                continue
            p = os.path.join(dp, fn)
            try:
                txt = open(p, encoding="utf-8", errors="ignore").read(512)
            except OSError:
                continue
            m = re.search(r"guid:\s*([0-9a-fA-F]{32})", txt)
            if m:
                out[m.group(1).lower()] = p[:-5]
    return out


def _extract_localized_key_ids(block: str) -> list[str]:
    return re.findall(r"m_KeyId:\s*(\d+)", block)


def _parse_yaml_section(txt: str, key: str) -> str:
    m = re.search(rf"^  {re.escape(key)}:(.*)$", txt, re.M)
    if not m:
        return ""
    start = m.end()
    rest = txt[start:]
    nxt = re.search(r"^  [A-Za-z_][A-Za-z0-9_]*:", rest, re.M)
    return rest[:nxt.start()] if nxt else rest


def _parse_baits(pf_idx: dict, key_en: dict, key_zh: dict, en_to_zh: dict) -> tuple[dict, dict[str, str]]:
    baits_root = os.path.join(UNITY_ASSETS, "Resources", "baits")
    fishable_root = os.path.join(UNITY_ASSETS, "Resources", "fishable")
    fishable_guids = _build_meta_guid_map(fishable_root)
    bait_guids = _build_meta_guid_map(baits_root)

    # Resolve fishable GUID -> prefab creature name
    fishable_to_creature = {}
    for fguid, fpath in fishable_guids.items():
        if not os.path.isfile(fpath):
            continue
        ftxt = open(fpath, encoding="utf-8", errors="ignore").read()
        m = re.search(r"_itemToSpawn:\s*\{[^}]*guid:\s*([0-9a-fA-F]{32})", ftxt)
        cname = ""
        if m:
            pguid = m.group(1).lower()
            pinfo = pf_idx.get(pguid)
            if pinfo:
                cname = os.path.splitext(os.path.basename(pinfo["source"]))[0]
        if not cname:
            m2 = re.search(r"m_Name:\s*(.+)", ftxt)
            if m2:
                cname = m2.group(1).strip()
        if cname:
            fishable_to_creature[fguid] = cname

    baits = {}
    guid_to_bait_name = {}
    for bguid, bpath in bait_guids.items():
        if not bpath.endswith(".asset") or not os.path.isfile(bpath):
            continue
        txt = open(bpath, encoding="utf-8", errors="ignore").read()
        m_name = re.search(r"^\s*m_Name:\s*(.+)$", txt, re.M)
        asset_name = m_name.group(1).strip() if m_name else os.path.splitext(os.path.basename(bpath))[0]
        if asset_name in ("Testing", "Empty Bait"):
            continue
        m_disp = re.search(r"^\s*_name:\s*(.*)$", txt, re.M)
        disp_name = (m_disp.group(1).strip() if m_disp else "") or asset_name
        m_desc = re.search(r"^\s*_description:\s*(.*)$", txt, re.M)
        desc = m_desc.group(1).strip() if m_desc else ""
        m_cost = re.search(r"^\s*_cost:\s*(-?\d+)", txt, re.M)
        cost = int(m_cost.group(1)) if m_cost else 0
        m_lost = re.search(r"^\s*_lostOnBaitChance:\s*([0-9.]+)", txt, re.M)
        lost_chance = float(m_lost.group(1)) if m_lost else 0.0
        m_ct = re.search(r"_catchTimeMinMax:\s*\{x:\s*([0-9.]+),\s*y:\s*([0-9.]+)\}", txt)
        ct_min = float(m_ct.group(1)) if m_ct else 1.5
        ct_max = float(m_ct.group(2)) if m_ct else 3.5
        m_reel = re.search(r"^\s*_requireReelingToCatch:\s*(\d+)", txt, re.M)
        req_reel = bool(int(m_reel.group(1))) if m_reel else True

        # Localized ZH name
        name_sec = _parse_yaml_section(txt, "_nameLocalized")
        nkeys = _extract_localized_key_ids(name_sec)
        zh = ""
        for kid in nkeys:
            if kid != "0" and kid in key_zh:
                zh = key_zh[kid]
                break
        if not zh:
            zh = en_to_zh.get(disp_name.lower(), en_to_zh.get(asset_name.lower(), disp_name))

        # Parse _itemWeights
        wsec = _parse_yaml_section(txt, "_itemWeights")
        weights = []
        for wm in re.finditer(r"fishable:\s*\{[^}]*guid:\s*([0-9a-fA-F]{32})[^}]*\}\s*\n\s*_weight:\s*([0-9.]+)", wsec):
            fguid = wm.group(1).lower()
            wval = float(wm.group(2))
            cname = fishable_to_creature.get(fguid, "")
            if cname:
                weights.append({"name": cname, "weight": wval})

        is_crab = ("crab" in asset_name.lower()) or (not req_reel)
        baits[asset_name] = {
            "name": asset_name,
            "displayName": disp_name,
            "zh": zh,
            "description": desc,
            "cost": cost,
            "lostOnBaitChance": lost_chance,
            "catchTimeMin": ct_min,
            "catchTimeMax": ct_max,
            "requireReeling": req_reel,
            "isCrabBait": is_crab,
            "weights": weights,
        }
        guid_to_bait_name[bguid] = asset_name

    return baits, guid_to_bait_name


def _parse_quest_asset(rel_path: str, pf_idx: dict, guid_to_bait: dict, key_en: dict, key_zh: dict) -> dict | None:
    full_p = os.path.join(REPO_ROOT, "rip", "unity", "ExportedProject", rel_path)
    if not os.path.isfile(full_p):
        return None
    txt = open(full_p, encoding="utf-8", errors="ignore").read()
    m_name = re.search(r"^\s*m_Name:\s*(.+)$", txt, re.M)
    qname = m_name.group(1).strip() if m_name else os.path.splitext(os.path.basename(rel_path))[0]
    m_type = re.search(r"^\s*_type:\s*(\d+)", txt, re.M)
    qtype = int(m_type.group(1)) if m_type else 0
    m_tot = re.search(r"^\s*_totalItems:\s*(\d+)", txt, re.M)
    total_items = int(m_tot.group(1)) if m_tot else 1
    m_onlyc = re.search(r"^\s*_onlyCreatures:\s*(\d+)", txt, re.M)
    only_creatures = bool(int(m_onlyc.group(1))) if m_onlyc else False
    m_isl = re.search(r"^\s*_islandToUnlock:\s*(\d+)", txt, re.M)
    island_unlock = int(m_isl.group(1)) if m_isl else 0

    qi_sec = _parse_yaml_section(txt, "_questItems")
    req_items = []
    for g in re.findall(r"guid:\s*([0-9a-fA-F]{32})", qi_sec):
        pinfo = pf_idx.get(g.lower())
        if pinfo:
            req_items.append(os.path.splitext(os.path.basename(pinfo["source"]))[0])

    bait_sec = _parse_yaml_section(txt, "_baitToReceive")
    bm = re.search(r"guid:\s*([0-9a-fA-F]{32})", bait_sec)
    bait_reward = guid_to_bait.get(bm.group(1).lower(), "") if bm else ""

    def _clean_rich(s: str) -> str:
        return re.sub(r"<[^>]+>", "", s).strip()

    def _lines_for(sec_name: str) -> tuple[list[str], list[str]]:
        sec = _parse_yaml_section(txt, sec_name)
        en_l, zh_l = [], []
        for kid in _extract_localized_key_ids(sec):
            if kid == "0":
                continue
            if kid in key_en:
                en_l.append(_clean_rich(key_en[kid]))
            if kid in key_zh:
                zh_l.append(_clean_rich(key_zh[kid]))
        return en_l, zh_l

    lines_en, lines_zh = _lines_for("_linesLocalized")
    recv_en, recv_zh = _lines_for("_onItemReceivedLinesLocalized")
    done_en, done_zh = _lines_for("_onQuestCompletedLinesLocalized")

    return {
        "name": qname,
        "type": qtype,
        "totalItems": total_items,
        "onlyCreatures": only_creatures,
        "questItems": req_items,
        "baitToReceive": bait_reward,
        "islandToUnlock": island_unlock,
        "linesEn": lines_en,
        "linesZh": lines_zh,
        "receivedEn": recv_en,
        "receivedZh": recv_zh,
        "completedEn": done_en,
        "completedZh": done_zh,
    }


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

    # Load EN/ZH string lookup (both by text and by KeyId)
    en_to_zh = {}
    key_en = {}
    key_zh = {}
    if os.path.isfile(STRINGS_PATH):
        st = json.load(open(STRINGS_PATH, encoding="utf-8"))
        en_tables = st.get("en", {})
        zh_tables = st.get("zh", {})
        for tname, entries in en_tables.items():
            for eid, ev in entries.items():
                if ev:
                    key_en[str(eid)] = ev.strip()
        for tname, entries in zh_tables.items():
            for eid, zv in entries.items():
                if zv:
                    key_zh[str(eid)] = zv.strip()
        for tname, entries in en_tables.items():
            prefix = tname.split("_")[0]
            zh_t = next((v for k, v in zh_tables.items() if k.split("_")[0] == prefix), {})
            for eid, ev in entries.items():
                zv = zh_t.get(eid, "")
                if ev and zv:
                    en_to_zh[ev.strip().lower()] = zv.strip()

    baits, guid_to_bait = _parse_baits(pf_idx, key_en, key_zh, en_to_zh)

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
        grills = []
        island_purchasables = []
        for nd in isc["nodes"].values():
            if nd["name"] == "PlayerSpawnPoint":
                sp_pos = [pos[0] + nd["localPosition"][0], pos[1] + nd["localPosition"][1], pos[2] + nd["localPosition"][2]]
            elif nd["name"] == "BoatSpawnPoint":
                boat_pos = [pos[0] + nd["localPosition"][0], pos[1] + nd["localPosition"][1], pos[2] + nd["localPosition"][2]]
            for c in nd["components"]:
                if c.get("classID") != 114:
                    continue
                sn = c.get("scriptName", "")
                f = c.get("fields", {})
                if sn == "NPC":
                    parsed_quests = []
                    for qref in f.get("_quests", []):
                        qp = qref.get("path", "") if isinstance(qref, dict) else ""
                        if qp:
                            pq = _parse_quest_asset(qp, pf_idx, guid_to_bait, key_en, key_zh)
                            if pq:
                                parsed_quests.append(pq)
                    npcs.append({
                        "name": nd["name"],
                        "id": int(f.get("_id", 0)),
                        "pos": [pos[0] + nd["localPosition"][0], pos[1] + nd["localPosition"][1], pos[2] + nd["localPosition"][2]],
                        "quests": parsed_quests,
                    })
                elif sn == "SlotMachine":
                    slots.append({"name": nd["name"], "pos": [pos[0] + nd["localPosition"][0], pos[1] + nd["localPosition"][1], pos[2] + nd["localPosition"][2]]})
                elif sn == "GrillBox":
                    grills.append({"name": nd["name"], "cookPerTick": float(f.get("_cookPerTick", 0.0025))})
                elif sn in ("ItemPurchasable", "BaitPurchasable", "SlotPurchasable", "BoatRadarPurchasable", "SharpnessPurchasable", "MotorPurchasable", "AttachmentPurchasable", "BulletPurchasable"):
                    pe = {
                        "nodeName": nd["name"],
                        "type": sn,
                        "isFree": bool(int(f.get("_isFree", 0))),
                        "customCost": int(f.get("_customCost", 0)),
                    }
                    if sn == "ItemPurchasable":
                        itref = f.get("_itemToPurchase", {})
                        iguid = itref.get("guid", "").lower() if isinstance(itref, dict) else ""
                        if iguid in pf_idx:
                            pe["itemName"] = os.path.splitext(os.path.basename(pf_idx[iguid]["source"]))[0]
                    elif sn == "BaitPurchasable":
                        bref = f.get("_bait", {})
                        bguid = bref.get("guid", "").lower() if isinstance(bref, dict) else ""
                        if bguid in guid_to_bait:
                            pe["baitName"] = guid_to_bait[bguid]
                    elif sn == "SlotPurchasable":
                        pe["maxSlot"] = int(f.get("_maxSlot", 4))
                    elif sn == "SharpnessPurchasable":
                        pe["maxSharpness"] = int(f.get("_maxSharpnessUpgrade", 3))
                    elif sn == "MotorPurchasable":
                        pe["motorIndex"] = int(f.get("_motorIndex", 1))
                    island_purchasables.append(pe)
        islands[sname] = {
            "index": idx,
            "scene": f"res://ripped/scenes/{sname}.tscn",
            "origin": pos,
            "playerSpawn": sp_pos,
            "boatSpawn": boat_pos,
            "npcs": npcs,
            "slotMachines": slots,
            "grillBoxes": grills,
            "purchasables": island_purchasables,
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
        "baits": baits,
        "other": other_prefabs,
        "audio": _build_audio_index(),
    }
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)
    print(f"game_data.json: creatures={len(creatures)} (bosses={len(bosses)}), baits={len(baits)}, purchasables={len(purchasables)}, weapons={len(weapons)}, rods={len(rods)}, npcs={len(npcs_prefabs)}, audio={len(out['audio'])}")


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
