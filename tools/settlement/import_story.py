"""Bake the supplied scenario's YAML cues and voice banks into a Godot resource.

Run from any directory with Python 3 and PyYAML after editing the first script.
Anchor groups to scene text, never to Markdown line numbers. Fail on missing voices.
"""
import json
import re
from pathlib import Path
import yaml

ROOT = Path(__file__).resolve().parents[2]
SCENARIO = ROOT / "docs/星穗镇_剧情稿/01_角色声音与三段样稿.md"
OUTPUT = ROOT / "scripts/settlement/story/FirstYearLines.gd"
STUDENTS = {"日奈":"hina_dress", "亚子":"ako_dress", "星野":"hoshino", "爱丽丝":"arisu_maid"}


def voices(text, anchor):
    # Each four-way set starts at a distinct cue. Two of the sets put
    # three alternate lines on the same line, separated by fullwidth slashes.
    section = text.split(anchor, 1)[1].split("> **[Beat", 1)[0]
    if anchor in ("以亚子为例", "以日奈为例"):
        section = anchor + section
    bank = {}
    for line in re.split(r"[／\n]", section):
        phrase = re.search("“([^”]+)”", line)
        if not phrase:
            continue
        who = [key for short, key in STUDENTS.items() if short in line[:phrase.start()]]
        if who:
            if len(who) > 1 or who[0] in bank:
                raise ValueError(f"Ambiguous speaker at {anchor}: {line}")
            bank[who[0]] = phrase[1]
        if len(bank) == 4:
            break
    if len(bank) != 4:
        raise ValueError(f"Missing speaker at {anchor}: {bank.keys()}")
    return bank


def main():
    story = SCENARIO.read_text(encoding="utf-8")
    records = {}
    for part in re.findall(r"```yaml\n(.*?)```", story, re.S):
        data = yaml.safe_load(part)
        if "event_id" not in data:
            continue
        event = data["event_id"]
        records[event] = {k: data[k] for k in ("recap", "choices", "missing_context") if k in data}
        if event == "ST01":
            records[event]["beats"] = data["beats"]
        elif event == "ST09":
            records[event]["clues"] = {r["when"].split('"')[1]: r["clue_key"] for r in data["branch_routing"]}
    assert records.keys() == {"ST01","ST06","ST08","ST09"}
    tags = {
        "pass":"考生确认通过", "bought":"has_tractor == true", "before_buy":"has_tractor == false",
        "congrats":"空闲同伴祝贺", "rest":"这两天上课辛苦了，下一班", "promise":"等你第一次下地作业时，我陪你",
        "fail":"考生的真实反应", "try_again":"考生重新站稳", "retake":"考生释然反应",
        "draft":"那张旧草稿要留作纪念吗", "second":"考生意识到分工的意义", "rotation":"在场交接",
        "return":"离家后的第一次牵挂", "normal_post":"日报末尾手写附言", "normal_reply":"同行者情绪变化",
        "home":"同行者收束句", "blocked_post":"手写附言（按 `keeper` 选句）", "blocked_reply":"以亚子为例",
        "quiet_post":"今日未排田间与施工班次", "quiet_reply":"以日奈为例", "farewell":"把发现带回日常生活",
    }
    banks = {key:voices(story, cue) for key,cue in tags.items()}
    # The short voice table is ordered by its own column titles. Do not
    # assume that a future script revision keeps the four students in order.
    table = story.split("### 6. 四人同题试音表",1)[1].split("## 三、",1)[0]
    rows = [[s.strip() for s in row.strip("|").split("|")] for row in table.splitlines() if row.startswith("|")]
    people = [next(code for name, code in STUDENTS.items() if name in title) for title in rows[0][1:]]
    for cue, key in [("晚饭只剩最后两份麦子","last_two"),("被老师直白夸奖","thanks"),("劝老师别忙太晚","late")]:
        replies = next(line[1:] for line in rows if cue in line[0])
        if len(people) != len(replies) or set(people) != set(STUDENTS.values()):
            raise ValueError("Voice table missing a speaker: " + cue)
        banks[key] = {person: text.strip("“”") for person, text in zip(people, replies)}
    for variant in ["water","transport","materials"]:
        section = story.split(f'project_category == "{variant}"', 1)[1]
        banks[variant] = voices(section,"岛貌与新道具")
        banks[variant+"_question"] = voices(section,"建立问题，不锁谜底")
        records["ST09"][variant] = re.search(r"^> \*\*旁白\*\*：(.+)$",section,re.M)[1].strip()
    records["ST06"]["letter"] = re.search(r"便签正文.+?“(.+?)”",story)[1]
    def encode(data):
        return json.dumps(data,ensure_ascii=False,indent="\t")
    OUTPUT.write_text("extends RefCounted\n\n## Generated from the authors’ scene and voice cues by tools/settlement/import_story.py.\nconst EVENTS := " + encode(records) + "\n\nconst VOICES := " + encode(banks) + "\n",encoding="utf-8")
    print(f"{len(records)} chapters, {sum(map(len,banks.values()))} character-specific lines")


if __name__ == "__main__":
    main()
