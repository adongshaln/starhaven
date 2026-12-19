"""生成复核候选，不自动替换运行时文本。Python 3.9+."""
import ast
import bisect
import collections
import hashlib
import json
import re
import subprocess
from pathlib import Path

PACK = Path(__file__).resolve().parents[1]
ROOT = PACK.parents[1]
J = ROOT.with_name(ROOT.name + "-J")
OUT = PACK / "03_文本清单"
HAN = re.compile(r"[\u3400-\u9fff]")
MARK = re.compile(r'\{[^{}\n]{1,64}\}|%%|%[-+0-9.*]*[sdifuxXovc]|\[/?(?:color|font|b|i|center|url|img)(?:=[^\]]+)?\]')
TOKEN = re.compile(r"""\#[^\n]*|\x22{3}[\s\S]*?\x22{3}|\x27{3}[\s\S]*?\x27{3}|"(?:\\[\s\S]|[^"\\\n])*"|'(?:\\[\s\S]|[^'\\\n])*'""")
FLAGS = re.compile(r'[A-Z]{2,}[ A-Z!?.]*$|[A-Z][a-z]+ [A-Za-z ]+$')
TUTORIAL = {"FirstSteps","Handbook","Welcome","BreezeCopy","Satchel","Atlas","Guidance","Passage","TownMessages","OfferingSheet","TermMenu","ZonePanel","CivicPages","CarePages","Planning","RiverHUD","DaySheet"}
STORY = {"FirstYearLines","Chronicle","Intervals"}
PEOPLE = {"ChibiProfile","CharacterCatalog","StudentRegistry","ResidentShelf","StudentPersona","GachaStage","RecruitPages","Gacha","BondPages","Fellowship","StreetTalk","AfterClass","ClubTable","Companion","AfterPages","Album","ClubEvening"}
LIMIT = 110
def gd(p, original=None):
    src = p.read_text(encoding="utf-8-sig") if original is None else original
    starts = [0] + [m.end() for m in re.finditer('\n',src)]
    positions = collections.Counter()
    for m in TOKEN.finditer(src):
        word=m.group()
        if word.startswith('#'):continue
        ln=bisect.bisect_right(starts,m.start())
        positions[ln]+=1
        try:v=ast.literal_eval(word)
        except (SyntaxError,ValueError):v=word[1:-1]
        if not isinstance(v,str) or not v.strip():continue
        if not HAN.search(v) and not (FLAGS.fullmatch(v) and len(v)<=100):continue
        yield f"{ln}.{positions[ln]}", v
def walk_json(obj, path='',scope=''):
    if isinstance(obj,dict):
        for k,v in obj.items():
            if HAN.search(k):yield path+'/'+k+'@key',k,"@key"
            yield from walk_json(v,path+'/'+k,k)
    elif isinstance(obj,list):
        for i,v in enumerate(obj):yield from walk_json(v,path+'/'+str(i),scope)
    elif isinstance(obj,str) and obj.strip() and (HAN.search(obj) or scope in {'text','title','subtitle','tag','quote','intro','hobby','dream'}):
        yield path,obj,scope
def label(p):
    if p.stem in STORY:return '06_既有故事'
    if p.stem in TUTORIAL:return '01_引导与操作'
    if p.stem in PEOPLE:return '04_同学与日常'
    if 'ui' in p.parts or 'view' in p.parts:return '02_页面与场景'
    return '03_经营与消息'
def quote(v):return json.dumps(v,ensure_ascii=False,separators=(',',':'))
def main():
    index={}
    def add(section,old,ref,hint=''):
        key = section[:2]+'-'+hashlib.sha256((section+'\0'+old).encode()).hexdigest()[:12]
        entry=index.setdefault(key,{'id':key,'group':section,'old':old,'refs':[],'flags':set()})
        assert entry['old']==old
        entry['refs'].append(ref)
        if hint:entry['flags'].add(hint)
        if len(old.strip())<=2:entry['flags'].add('短词或逻辑值')
        if not HAN.search(old):entry['flags'].add('外文复核')
    files=list((ROOT/'scripts').rglob('*.gd'))+list((ROOT/'scenes').rglob('*.tscn'))+[ROOT/'project.godot']
    files+=list((ROOT/'assets').rglob('*.tscn'))+list((ROOT/'assets').rglob('*.tres'))
    for p in sorted(files):
        for pos,v in gd(p):
            add(label(p),v,f"{p.relative_to(ROOT)}:{pos}",'留意授权和署名' if p.stem=='Notices' else '')
    # Compare work-in-progress against its own base. A newer line in the
    # main game must not resurrect discarded copy as an upcoming feature.
    if (J/'scripts/settlement').is_dir():
        base='e2f09d84b8ea26054e2174f7a6293f27031027ab'
        changed=subprocess.check_output(['git','-C',str(J),'diff','--name-only',base,'--','scripts/settlement']).decode().splitlines()
        for rel in sorted(changed):
            p=J/rel
            if p.suffix!='.gd' or not p.is_file():continue
            orig=subprocess.run(['git','-C',str(J),'show',base+':'+rel],capture_output=True)
            seen=collections.Counter(v for _,v in gd(p,orig.stdout.decode())) if orig.returncode==0 else collections.Counter()
            for pos,v in gd(p):
                if seen.get(v,0):
                    seen[v]-=1
                    continue
                add('08_待集成',v,f'J/{rel}:{pos}','J未合入')
    data=list((ROOT/'assets/data').rglob('*.json'))+[ROOT/'assets/library/manifest.json',ROOT/'assets/audio/CREDITS.json']
    data+=[ROOT/'docs/星穗镇_模拟城市设计/内容交付'/f'ui_{i}.json' for i in [22,23]]
    for p in sorted(data):
        obj=json.loads(p.read_text(encoding='utf8'))
        for pos,v,k in walk_json(obj):
            section='07_专名与技术';hint='专名、元数据或匹配词，保护'
            if k in ['text','tag','title','subtitle','label'] and p.stem!='CREDITS':
                section,hint='05_功能词条','保留变量和键'
            if p.stem=='gacha_students' and k in ['quote','intro','dream','hobby']:
                section,hint='04_同学与日常','人物资料，核事实及来源'
            if p.stem in ('ui_22','ui_23'):
                section,hint='08_待集成',p.stem
            add(section,v,f"{p.relative_to(ROOT)}#{pos}",hint)
    buckets=collections.defaultdict(list)
    for row in index.values():
        row['flags']=sorted(row['flags'])
        row['placeholders']=MARK.findall(row['old'])
        buckets[row['group']].append(row)
    OUT.mkdir(exist_ok=True)
    (OUT/'来源.jsonl').write_text(''.join(quote(r)+'\n' for r in index.values()),encoding='utf8')
    table=['# 现行文本与候选清单','', '快照含主游戏 0.21、未合入的 J 增量和 0.22 / 0.23 的独立文案。按类别与原文精确去重。每个候选须结合调用处判定。','', '| 组 | 候选 | 位置 | 分册 |','|---|---:|---:|---:|']
    for group,rows in sorted(buckets.items()):
        n=(len(rows)+LIMIT-1)//LIMIT
        table.append(f"| {group} | {len(rows)} | {sum(len(r['refs']) for r in rows)} | {n} |")
        for i in range(n):
            part=rows[i*LIMIT:(i+1)*LIMIT]
            out=[]
            for r in part:
                obj={'id':r['id'],'old':r['old'],'at':r['refs'][0],'n':len(r['refs'])}
                if r['flags']:obj['flags']=r['flags']
                if r['placeholders']:obj['params']=r['placeholders']
                out.append(quote(obj))
            (OUT/f"{group}_{i+1:02}.jsonl").write_text('\n'.join(out)+'\n',encoding='utf8')
    counts=(len(index),sum(len(r['refs']) for r in index.values()))
    table.extend([f'| 总计 | {counts[0]} | {counts[1]} | |','','脚本位置用行号与该行字符串序号，JSON 用字段路径。来源.jsonl 存全部引用。每册最多 110 项。J/ 为独立测试分支，资料只作备稿。','', '范围含脚本、场景、运行时数据和未合入文案。自动扫描含中文的字符串及部分外文候选，会收录程序常量、片段和专名。动态拼句、纯符号、图片内文字及最终排版另需实机复核。不得仅据扫描量宣称成稿量或上线量。'])
    (OUT/'清单说明.md').write_text('\n'.join(table)+'\n',encoding='utf8')
    print('\n'.join(table[:16]))
if __name__=='__main__':main()
