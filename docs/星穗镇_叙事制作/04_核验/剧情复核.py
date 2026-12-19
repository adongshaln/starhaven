"""Read authored JSON scenes; flag import risks without rewriting any source."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re

PACK=Path(__file__).resolve().parents[1]
ENGINE=PACK.parents[1]/'scripts/settlement/story'

def children(node):
    if isinstance(node,dict):
        yield node
        for value in node.values():yield from children(value)
    elif isinstance(node,list):
        for value in node:yield from children(value)

def keys_for_existing_saves():
    src=(ENGINE/'FirstYearLines.gd').read_text()
    events,_=json.JSONDecoder().raw_decode(src.split('const EVENTS := ',1)[1])
    pairs={}
    for key,data in events.items():
        for node in children(data):
            if node.get('id') and node.get('memory_tag'):
                pairs[key,node['id']]=node['memory_tag']
    for line in (ENGINE/'Intervals.gd').read_text().splitlines():
        for option,tag in re.findall(r'"id":"([^"]+)","memory_tag":"(ST13/[^"]+)"',line):
            pairs['ST13',option]=tag
    titles=dict(re.findall(r'"(ST[0-9]{2})"\s*:\s*"([^"]+)"',(ENGINE/'Chronicle.gd').read_text()))
    return titles,pairs

def read_scenes(base):
    events=[]
    problems=[]
    for path in sorted(base.rglob('*')):
        if path.suffix not in ['.json','.jsonl']:continue
        rel=str(path.relative_to(base))
        raw=path.read_text(encoding='utf-8-sig')
        parts=[raw] if path.suffix=='.json' else raw.splitlines()
        for n,s in enumerate(parts,1):
            if not s.strip():continue
            try:doc=json.loads(s)
            except json.JSONDecodeError as err:
                problems.append((rel,'JSON 解析失败，记录 '+str(n)+'，'+str(err)))
                continue
            for obj in children(doc):
                if not isinstance(obj.get('beats'),list):continue
                if 'event_id' not in obj and 'id' not in obj:
                    problems.append((rel,'有 beats 的对象缺少事件编号，核对是否为子分支'))
                    continue
                events.append((rel,obj))
    return events,problems

def review(folder):
    titles,existing=keys_for_existing_saves()
    events,problems=read_scenes(folder)
    seen=Counter()
    words=Counter()
    present=set()
    memory=set()
    total=choices=0
    for rel,item in events:
        name=str(item.get('event_id') or item.get('id') or '')
        key=rel+' / '+name
        seen[name]+=1
        if name in titles:present.add(name)
        if not item.get('recap') and not item.get('summary'):problems.append((key,'核对跳过摘要'))
        if not item.get('once_key'):problems.append((key,'核对重复触发条件或一次性键'))
        if not item['beats']:problems.append((key,'空场景'))
        for i,beat in enumerate(item['beats']):
            total+=1
            if not isinstance(beat,dict):
                problems.append((key,'第 '+str(i+1)+' 拍格式需适配'))
                continue
            body=beat.get('text')
            if isinstance(body,str) and len(body.strip())>=16:words[body.strip()]+=1
        for obj in children(item):
            opts=obj.get('choices')
            if not isinstance(opts,list) or not opts:continue
            choices+=1
            if len(opts)>3:problems.append((key,'多于三个选项，检查数字键与页面布局'))
            opt_ids=set()
            for option in opts:
                if not isinstance(option,dict) or not all(option.get(k) for k in ['id','memory_tag','label']):
                    problems.append((key,'选项缺少 id、memory_tag 或 label，导入前需适配'))
                    continue
                label=str(option['id'])
                if label in opt_ids:problems.append((key,'同一组出现重复选项 '+label))
                opt_ids.add(label)
                memory.add((name,label,str(option['memory_tag'])))
    for name,count in seen.items():
        if count>1:problems.append((name,'事件编号出现 '+str(count)+' 次，请确认分支和存档键是否已分开'))
    repeated=[[s,n] for s,n in words.most_common() if n>1]
    checks=[]
    for (key,opt),tag in existing.items():
        state='直接对应' if (key,opt,tag) in memory else ('待核对映射' if key in present else '未收录或另表映射')
        checks.append([key,opt,tag,state])
    return {'events':len(events),'event_ids':len(seen),'beats':total,'choices':choices,
            'original_ids':titles,'original_choices':checks,'issues':problems,'repeated':repeated}

if __name__=='__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--write',action='store_true')
    args=cli.parse_args()
    data=review(PACK/'01_故事')
    if args.write:
        (PACK/'04_核验'/'剧情核对.json').write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n')
    print('含编号与 beats 的记录',data['events'],'分镜拍数',data['beats'],'选择组',data['choices'])
    print('现版编号',len(data['original_ids']),'现版选项与记忆映射',len(data['original_choices']),'待核查',len(data['issues']))
    print('仅统计识别到的结构化正文。分支不能累加为一次首通的时长。')
