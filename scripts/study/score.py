"""Only aggregated counters leave the runner, never the game, the prompts or the documents."""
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
    info.update(pages=game['total_pages'],title=game['title'][:60],chapters=len(chapters),notes=count('note'),
        quiz=count('quiz'),choices=count('choice'),dialogues=count('say'),commands=len(commands),
        source_pages=len(set(c['page'] for c in cues)),last_source=max((c['page'] for c in cues),default=0),
        max_line=max((len(c['text']) for c in commands if c['op']=='say'),default=0))
    print(path.stem,info)
Path('report').mkdir(exist_ok=True)
Path('report/study.json').write_text(json.dumps(results,ensure_ascii=False,indent=2),encoding='utf-8')
