"""Report counters without uploading the documents, dialogue, games or prompts."""
import json, sys
from pathlib import Path
root=Path(sys.argv[1])
results=json.loads((root/'sources.json').read_text())
for path in root.glob('*.game'):
    game=json.loads(path.read_text(encoding='utf8'))
    chapters=game['chapters']
    commands=[c for ch in chapters for c in ch['script']]
    cues=[s['cue'] for ch in chapters for s in ch.get('sources',[])]
    count=lambda key:sum(c['op']==key for c in commands)
    info=results[path.stem]
    info.update(json.loads(path.with_suffix('.stats').read_text()))
    revised=json.loads(path.with_suffix('.updated').read_text(encoding='utf8'))
    changed=[]
    k=info['sample_chapter']
    base=game['chapters'][k]
    chapter=revised['chapters'][k]
    protected={n for src in base.get('sources',[]) for n in range(src['start'],src['end'])}
    for i,(a,b) in enumerate(zip(base['script'],chapter['script'],strict=True)):
        if a==b: continue
        assert i not in protected and a['op']==b['op']=='say'
        if a['text']!=b['text']: changed.append(b['text'])
        for key in ['text','expr']:
            if key in b: a[key]=b[key]
    base['source']=chapter['source']
    assert game==revised, "a protected field was modified"
    if info["api_mode"]=="fixture":
        assert len(changed)==min(2,info['requested_lines']), 'fixture replies failed to apply'
    info.update(changed_lines=len(changed),source_blocks=len(cues),chapter_cards=count('chapter'),
        chapter_quizzes=[sum(c['op']=='quiz' for c in chapter['script']) for chapter in chapters])
    for mode in ['unscaled','plain']:
        variant=path.with_suffix('.'+mode)
        if variant.exists():
            other=json.loads(variant.read_text(encoding='utf-8'))
            info[mode+'_quizzes']=sum(c["op"]=="quiz" for ch in other["chapters"] for c in ch["script"])
    info.update(pages=game['total_pages'],title=game['title'][:60],chapters=len(chapters),notes=count('note'),
        quiz=count('quiz'),choices=count('choice'),dialogues=count('say'),commands=len(commands),
        source_pages=len(set(c['page'] for c in cues)),last_source=max((c['page'] for c in cues),default=0),
        max_line=max((len(c['text']) for c in commands if c['op']=='say'),default=0))
    print(path.stem,info)
Path('report').mkdir(exist_ok=True)
Path('report/study.json').write_text(json.dumps(results,ensure_ascii=False,indent=2),encoding='utf-8')
missing=[name for name,item in results.items() if not item.get('finished')]
if missing:
    raise SystemExit('Incomplete native trials: '+', '.join(missing))
