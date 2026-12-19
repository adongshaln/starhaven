#!/usr/bin/env python3
"""
Build the offline Blue Archive gacha student database (assets/data/gacha_students.json)
by cross-matching all Cafe-ready 3D student GLBs in assets/library/characters_all/
with official Simplified Chinese metadata from SchaleDB (schaledb.com).
"""

import hashlib
import json
import os
import re
import urllib.request

PROJ = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
LOCAL_MANIFEST = os.path.join(PROJ, "assets", "library", "characters_all", "manifest_all_students.json")
OUT_JSON = os.path.join(PROJ, "assets", "data", "gacha_students.json")

SCHALE_CN_URL = "https://schaledb.com/data/cn/students.min.json"
SCHALE_LOC_URL = "https://schaledb.com/data/cn/localization.min.json"

# Existing 14 core settlement students (preserving exact IDs, upgraded 1K GLB paths, interests & dreams)
CORE_BY_FILE = {
    "Arisu (Maid).glb": ("arisu_maid", "res://assets/library/characters/arisu_maid.glb", "农艺", "把第一次收成写进冒险日志"),
    "Hina (Dress).glb": ("hina_dress", "res://assets/characters/hina_dress.glb", "水利", "晚饭后安静地听完一首曲子"),
    "Ako (Dress).glb": ("ako_dress", "res://assets/characters/ako_dress.glb", "营造", "把手账和屋里的便签重新分色"),
    "Hoshino.glb": ("hoshino", "res://assets/characters/chibi.glb", "料理", "在河边晒着太阳睡一个午觉"),
    "Shiroko (Riding).glb": ("shiroko_riding", "res://assets/library/characters/shiroko_riding.glb", "航务", "沿着新河道跑一趟"),
    "Yuuka (Pajama).glb": ("yuuka_pajama", "res://assets/library/characters/yuuka_pajama.glb", "机械", "给大家做一本能看懂的账"),
    "Noa (Pajama).glb": ("noa_pajama", "res://assets/library/characters/noa_pajama.glb", "矿务", "记下每一块带回来的石头"),
    "Momoi (Maid).glb": ("momoi_maid", "res://assets/library/characters/momoi_maid.glb", "机械", "设计一张只有自己能过的地图"),
    "Midori (Maid).glb": ("midori_maid", "res://assets/library/characters/midori_maid.glb", "农艺", "留下一页四季叶脉的拓印"),
    "Mika.glb": ("mika", "res://assets/library/characters/mika.glb", "料理", "烤一份可以分给同桌的蛋糕"),
    "Mari (Idol).glb": ("mari_idol", "res://assets/library/characters/mari_idol.glb", "水利", "在花架下听一会儿风"),
    "Kazusa (Band).glb": ("kazusa_band", "res://assets/library/characters/kazusa_band.glb", "矿务", "找一处回声好听的排练场"),
    "Aru (Dress).glb": ("aru_dress", "res://assets/library/characters/aru_dress.glb", "营造", "把门牌最上面那一颗星擦亮"),
    "Kisaki.glb": ("kisaki", "res://assets/library/characters/kisaki.glb", "航务", "等茶凉一点再看落日"),
}

# Two extra already-imported upgraded 1K uniform variants
UPGRADED_EXTRA_BY_FILE = {
    "Ako.glb": "res://assets/characters/ako.glb",
    "Hina.glb": "res://assets/library/characters/hina.glb",
}

SCHOOL_COLORS = {
    "Millennium": "#5B9EE8",
    "Gehenna": "#A95B86",
    "Trinity": "#E59BB8",
    "Abydos": "#58B8C8",
    "Hyakkiyako": "#E37B8E",
    "Shanhaijing": "#4AA889",
    "RedWinter": "#CC5C64",
    "Valkyrie": "#5980B8",
    "SRT": "#527B96",
    "Arius": "#6C72A8",
    "Highlander": "#5D94A8",
    "WildHunt": "#9A6EB8",
    "ETC": "#6B86C4",
}

CLUB_SKILL = {
    "GameDev": "机械",
    "Engineer": "机械",
    "Veritas": "机械",
    "TrainingClub": "机械",
    "CleanNClearing": "营造",
    "TheSeminar": "商贸",
    "FoodService": "料理",
    "GourmetClub": "料理",
    "HoukagoDessert": "料理",
    "Shanhaijing": "料理",
    "ChineseAlchemy": "料理",
    "BlackTortoise": "料理",
    "Countermeasure": "航务",
    "RABBITPlatoon": "航务",
    "Kohshinjo68": "商贸",
    "PandemoniumSociety": "营造",
    "Fuuki": "水利",
    "TeaParty": "商贸",
    "Sisterhood": "水利",
    "Justice": "营造",
    "RemedialKnights": "农艺",
    "MakeUpWorkClub": "农艺",
    "BookClub": "农艺",
    "Vigilante": "矿务",
    "MatsuriOffice": "营造",
    "Ninpo": "航务",
    "YinYang": "水利",
    "Hyakkaryouran": "营造",
    "RedWinterOffice": "营造",
    "SpecOps227": "矿务",
    "KnowledgeLiberationFront": "农艺",
    "LaborParty": "矿务",
    "PublicPeaceBureau": "航务",
    "PublicSafety": "营造",
    "Arius": "矿务",
}

SKILLS = ["农艺", "水利", "机械", "矿务", "营造", "料理", "航务", "商贸"]

DREAM_BY_SKILL = {
    "农艺": "照料出一片长势最好的试验田",
    "水利": "把河湾的水渠和喷头调到最顺手",
    "机械": "把镇上的农机与工具保养得像新的一样",
    "矿务": "从矿廊深处带回闪闪发亮的矿石样本",
    "营造": "想让大家回屋有暖灯和软床",
    "料理": "用刚收的食材为大家端上一锅热饭",
    "航务": "乘着清晨的海风去看看更远的外岛",
    "商贸": "把河湾集市的摊位打理得红红火火",
}

# Skip duplicate technical variants that share exact same SchaleDB ID as a better primary GLB
SKIP_TECH_VARIANTS = {
    "Arisu (Battle) (Carrier).glb",
    "Arisu (Battle) (Scenario).glb",
    "Eimi (Battle) (Carrier).glb",
    "Eimi (Battle) (Scenario).glb",
    "Kei (Carrier).glb",
    "Kei (Carrier 2).glb",
    "Kei (Scenario 1).glb",
    "Kei (Scenario 2).glb",
    "Rio (Battle) (Scenario).glb",
    "Toki (Battle) (Scenario).glb",
    "Toki (Cafe).glb",
    "Yuzu (Battle) (Carrier).glb",
}


def fetch_json(url: str):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    return json.loads(urllib.request.urlopen(req, timeout=30).read().decode("utf-8"))


def slugify_id(en_name: str) -> str:
    s = en_name.lower().replace("＊", "_").replace("*", "_")
    s = re.sub(r"[^a-z0-9]+", "_", s).strip("_")
    return "ba_" + s


def pick_skill(club: str, sid: str) -> str:
    if club in CLUB_SKILL:
        return CLUB_SKILL[club]
    h = int(hashlib.md5(sid.encode("utf-8")).hexdigest()[:8], 16)
    return SKILLS[h % len(SKILLS)]


def parse_height_m(raw: str) -> float:
    m = re.search(r"(\d{2,3})", str(raw or ""))
    if not m:
        return 1.27
    cm = float(m.group(1))
    # Map 135..175 cm into cohesive miniature height 1.18..1.34 m
    t = max(0.0, min(1.0, (cm - 135.0) / 40.0))
    return round(1.18 + t * 0.16, 3)


def main():
    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    local_data = json.load(open(LOCAL_MANIFEST, encoding="utf-8"))
    cn_raw = fetch_json(SCHALE_CN_URL)
    loc = fetch_json(SCHALE_LOC_URL)

    school_cn_map = loc.get("School", {})
    club_cn_map = loc.get("Club", {})
    cn_by_id = {int(v["Id"]): v for v in cn_raw.values()}

    entries = []
    used_ids = set()
    seen_schale_ids = set()

    # Process core students first so they claim their SchaleDB IDs cleanly
    local_students = local_data["students"]
    ordered = sorted(
        local_students,
        key=lambda x: (0 if x["file"] in CORE_BY_FILE else (1 if x["file"] in UPGRADED_EXTRA_BY_FILE else 2), x["name"].lower()),
    )

    for st in ordered:
        fname = st["file"]
        if fname in SKIP_TECH_VARIANTS:
            continue
        if not (st.get("has_cafe_idle") and st.get("has_cafe_walk")):
            continue
        schale_id = st.get("icon")
        if not isinstance(schale_id, int) or schale_id not in cn_by_id:
            continue
        if schale_id in seen_schale_ids:
            continue
        seen_schale_ids.add(schale_id)

        rec = cn_by_id[schale_id]
        school_code = str(rec.get("School", "ETC"))
        club_code = str(rec.get("Club", ""))
        school_cn = str(school_cn_map.get(school_code, school_code))
        club_cn = str(club_cn_map.get(club_code, club_code))
        star = int(rec.get("StarGrade", 3))
        lim_raw = rec.get("IsLimited", [0])
        lim_code = int(lim_raw[0]) if isinstance(lim_raw, list) and lim_raw else int(lim_raw)
        # pool_type: "regular" (0, 4), "limited" (1), "event" (2), "fes" (3)
        pool_type = {0: "regular", 4: "regular", 1: "limited", 2: "event", 3: "fes"}.get(lim_code, "regular")

        if fname in CORE_BY_FILE:
            cid, glb_path, skill, dream = CORE_BY_FILE[fname]
            is_core = True
        else:
            cid = slugify_id(st["name"])
            if cid in used_ids:
                cid = f"{cid}_{schale_id}"
            glb_path = UPGRADED_EXTRA_BY_FILE.get(fname, f"res://assets/library/characters_all/{fname}")
            skill = pick_skill(club_code, cid)
            dream = DREAM_BY_SKILL[skill]
            is_core = False

        used_ids.add(cid)
        cn_name = str(rec.get("Name", st["name"])).strip()
        fam = str(rec.get("FamilyName", "")).strip()
        pers = str(rec.get("PersonalName", "")).strip()
        full_name = f"{fam}{pers}".strip() or cn_name
        quote = str(rec.get("CharacterSSRNew", "")).strip()
        if not quote:
            quote = f"老师，从今天起我也会在星穗镇认真努力的！请多关照。"
        intro = str(rec.get("ProfileIntroduction", "")).strip().replace("\n\n", "\n")
        if len(intro) > 140:
            intro = intro[:139].rstrip() + "…"

        entries.append({
            "id": cid,
            "schale_id": schale_id,
            "name": cn_name,
            "full_name": full_name,
            "en_name": st["name"],
            "base": st.get("base", st["name"]),
            "variant": st.get("variant", ""),
            "star": star,
            "pool_type": pool_type,
            "school_code": school_code,
            "school": school_cn,
            "club": club_cn,
            "accent": SCHOOL_COLORS.get(school_code, "#6B86C4"),
            "skill": skill,
            "dream": dream,
            "quote": quote,
            "intro": intro,
            "hobby": str(rec.get("Hobby", "")).strip(),
            "birthday": str(rec.get("Birthday", "")).strip(),
            "height_m": parse_height_m(rec.get("CharHeightMetric", "")),
            "glb_path": glb_path,
            "is_core": is_core,
        })

    entries.sort(key=lambda e: (-e["star"], e["school"], e["en_name"].lower()))
    by_id = {e["id"]: e for e in entries}

    def existing(ids):
        return [x for x in ids if x in by_id]

    # Curated rotating banners (referencing verified IDs in our pool!)
    banners = [
        {
            "id": "fes_starhaven",
            "title": "星穗庆典 · FES 双倍招募",
            "subtitle": "3★ 概率翻倍至 6.0%！全体 FES 限定学生集结登场",
            "tag": "FES 6%",
            "color": "#C9528F",
            "rate_3": 0.060,
            "rate_2": 0.185,
            "rate_pickup": 0.014,
            "include_fes": True,
            "include_limited": True,
            "pickup_ids": existing(["ba_shiroko_terror", "mika", "hina_dress", "ba_wakamo", "ba_hanako_swimsuit"]),
            "featured_id": "ba_shiroko_terror" if "ba_shiroko_terror" in by_id else "mika",
        },
        {
            "id": "pickup_millennium",
            "title": "千禧年与阿拜多斯精选",
            "subtitle": "热门社团明星概率提升 · 附带 200 招募点数直换保底",
            "tag": "UP 招募",
            "color": "#457FD6",
            "rate_3": 0.030,
            "rate_2": 0.185,
            "rate_pickup": 0.012,
            "include_fes": False,
            "include_limited": True,
            "pickup_ids": existing(["ba_toki_bunny_girl", "ba_shiroko_swimsuit", "ba_yuuka_sportswear", "ba_arisu", "ba_rio"]),
            "featured_id": "ba_toki_bunny_girl" if "ba_toki_bunny_girl" in by_id else "arisu_maid",
        },
        {
            "id": "pickup_trinity",
            "title": "崔尼蒂与歌赫娜茶会特招",
            "subtitle": "茶话会与风纪便利屋人气角色概率大幅提升",
            "tag": "UP 招募",
            "color": "#C96A92",
            "rate_3": 0.030,
            "rate_2": 0.185,
            "rate_pickup": 0.012,
            "include_fes": False,
            "include_limited": True,
            "pickup_ids": existing(["ba_seia", "ba_nagisa", "aru_dress", "ba_azusa_swimsuit", "ba_ibuki"]),
            "featured_id": "ba_seia" if "ba_seia" in by_id else "mika",
        },
        {
            "id": "pickup_oriental",
            "title": "山海经与百鬼夜行游园特招",
            "subtitle": "东方雅韵与祭典限定角色携手造访河湾小镇",
            "tag": "限定 UP",
            "color": "#268C78",
            "rate_3": 0.030,
            "rate_2": 0.185,
            "rate_pickup": 0.012,
            "include_fes": False,
            "include_limited": True,
            "pickup_ids": existing(["kisaki", "ba_wakamo_swimsuit", "ba_izuna_swimsuit", "ba_shun_kid", "ba_kokona"]),
            "featured_id": "kisaki",
        },
        {
            "id": "regular_pool",
            "title": "星穗镇常驻招募",
            "subtitle": "收录全部常驻与活动伙伴，随时欢迎新同学报到",
            "tag": "常驻池",
            "color": "#485ABC",
            "rate_3": 0.030,
            "rate_2": 0.185,
            "rate_pickup": 0.0,
            "include_fes": False,
            "include_limited": False,
            "pickup_ids": [],
            "featured_id": "ba_aru" if "ba_aru" in by_id else "arisu_maid",
        },
    ]

    star_counts = {1: 0, 2: 0, 3: 0}
    pool_counts = {}
    for e in entries:
        star_counts[e["star"]] = star_counts.get(e["star"], 0) + 1
        pool_counts[e["pool_type"]] = pool_counts.get(e["pool_type"], 0) + 1

    out = {
        "schema_version": 1,
        "source": "SchaleDB CN + kotonbu/BlueArchiveModels (eb41e623b3)",
        "summary": {
            "total": len(entries),
            "stars": star_counts,
            "pool_types": pool_counts,
            "core_count": sum(1 for e in entries if e["is_core"]),
        },
        "banners": banners,
        "students": entries,
    }
    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)

    print("Wrote:", OUT_JSON, f"({os.path.getsize(OUT_JSON)/1024:.1f} KB)")
    print("Summary:", json.dumps(out["summary"], ensure_ascii=False))
    for b in banners:
        print(f"  Banner {b['id']:20s}: featured={b['featured_id']} pickups={b['pickup_ids']}")


if __name__ == "__main__":
    main()
