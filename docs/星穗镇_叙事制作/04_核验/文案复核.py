"""核验创作资料，绝不改动游戏。加 --write 生成可浏览的结果。"""
import argparse
from collections import Counter
from pathlib import Path
import json
import re
import sys

HOME=Path(__file__).resolve().parents[1]
sys.dont_write_bytecode=True
from 提取 import MARK

def bad_change(row):
    return ValueError(str(row)[:120])
def check(root):
    src=root/'03_文本清单'
    under=root/'02_文案'/'审校'
    reference={}
    pages={}
    issues=[]
    alerts=[]
    credit=Counter()
    seen={}
    for line in (src/'来源.jsonl').read_text().splitlines():
        r=json.loads(line)
        if r['id'] in reference or not r['refs']:raise bad_change(r['id'])
        reference[r['id']]=r
    for file in sorted(src.glob('[0-9][0-9]_*.jsonl')):
        for line in file.read_text().splitlines():
            item=json.loads(line)
            idx=item['id']
            if idx in pages or item['old']!=reference[idx]['old'] or item['n']!=len(reference[idx]['refs']) or item.get('params',[])!=reference[idx]['placeholders']:
                raise bad_change(idx)
            pages[idx]=file.stem
    if reference.keys()!=pages.keys():raise bad_change('清单与分册不相符')
    for path in sorted(under.rglob('*.jsonl')):
        for no,line in enumerate(path.read_text().splitlines(),1):
            at=str(path.relative_to(under))+':'+str(no)
            if not line.strip():continue
            try:
                item=json.loads(line)
                if not isinstance(item,dict):raise bad_change('每行应为一个对象')
                if ('id' in item)==('ids' in item):raise bad_change('需要 id 或 ids 其中一项')
                ids=item['ids'] if 'ids' in item else [item['id']]
                op=item.get('op')
                if not isinstance(ids,list) or not ids or not all(isinstance(i,str) and i in reference for i in ids):raise bad_change('缺少 ID 或 ID 不在清单中 '+str(ids)[:75])
                if len(ids)!=len(set(ids)) or any(i in seen for i in ids):raise bad_change('重复 ID '+str([i for i in ids if i in seen or ids.count(i)>1])[:82])
                if op not in ('改写','保留','保护','待核'):raise bad_change('缺少有效审校动作')
                if not isinstance(item.get('note'),str) or not item['note'].strip():raise bad_change('缺少说明')
                if op=='改写':
                    if len(ids)!=1:raise bad_change('改稿须逐条给出')
                    idx=ids[0]
                    r=reference[idx]
                    old=r['old']
                    new=item.get('new')
                    if not isinstance(new,str) or not new.strip() or old==new:raise bad_change('新句为空或与原文相同')
                    before=MARK.findall(old)
                    after=MARK.findall(new)
                    named=lambda x:Counter(v for v in x if v.startswith('{'))
                    order=lambda x:[v for v in x if not v.startswith('{')]
                    if named(before)!=named(after) or order(before)!=order(after):raise bad_change(idx+' 格式参数或标记发生变化 '+str(before)+' → '+str(after))
                    if len(new)>max(len(old)*1.35,len(old)+6):alerts.append([at,idx,'核对长度'])
                    if old.count('\n')!=new.count('\n'):alerts.append([at,idx,'核对换行'])
                    if len(r['refs'])>1:alerts.append([at,idx,'跨位置复核'])
                    if r['group'].startswith('07') or '留意授权和署名' in r['flags']:alerts.append([at,idx,'保护项需人工复核'])
                    number=lambda x:re.findall(r'\d+(?:[.:]\d+)?%?',MARK.sub('',x))
                    if number(new)!=number(old):alerts.append([at,idx,'核对数字'])
                elif item.get('new'):raise bad_change('有新句时请标为改写')
                for key in ids:
                    seen[key]=op
                    credit[op]+=1
            except (ValueError,TypeError,KeyError) as exc:issues.append([at,str(exc)[:220]])
    return reference,pages,credit,seen,issues,alerts

def render(data):
    reference,pages,credit,seen,issues,alerts=data
    total=len(reference)
    result=['# 星穗镇 · 文案核验快照','',f'分册 {len(set(pages.values()))} 份，候选 {total:,} 组，共 {sum(len(r["refs"]) for r in reference.values()):,} 个来源位置。已登记 {len(seen):,}，未登记 {total-len(seen):,}，格式错误 {len(issues):,}，需人工检查 {len(alerts):,} 处。','', '这里只统计可识别的审校记录。待核、专名保护、未检查的动态拼句和实际接入不计为改写。','', '| 分组 | 候选 | 改写 | 保留 | 保护 | 待核 | 未登记 |','|---|---:|---:|---:|---:|---:|---:|']
    for group in sorted(set(r['group'] for r in reference.values())):
        x=Counter(seen.get(i,'未登记') for i,r in reference.items() if r['group']==group)
        result.append('| '+group+' | '+str(sum(x.values()))+' | '+' | '.join(str(x[k]) for k in ['改写','保留','保护','待核','未登记'])+' |')
    result+=['', '## 需要复核的记录','']+['- '+' / '.join(row) for row in (issues+alerts)[:40]]
    if not issues and not alerts: result.append('尚无格式警告。')
    return '\n'.join(result)+'\n'

if __name__=='__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--write',action='store_true')
    options=cli.parse_args()
    report=check(HOME)
    msg=render(report)
    print(msg)
    if options.write:
        base=HOME/'04_核验'
        (base/'文案进度.md').write_text(msg)
        (base/'需核对.json').write_text(json.dumps(dict(errors=report[-2],alerts=report[-1]),ensure_ascii=False,indent=2)+'\n')
    sys.exit(1 if report[-2] else 0)
