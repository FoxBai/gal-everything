"""Download public originals into the disposable test workspace. Do not publish document contents."""
import hashlib, json, os, re, subprocess, sys
from pathlib import Path
from lxml import html

SOURCES = {
    'physics24': 'https://hasler.ece.gatech.edu/Courses/MachineLearning/FoundationalPapers/Hopfield_1982_pnas.pdf',
    'physics25': 'https://zenodo.org/records/1233847/files/article.pdf',
    'physics26': 'https://arxiv.org/pdf/1311.5238',
    'attention': 'https://arxiv.org/pdf/1706.03762',
    'psp': 'https://www.playstation.com/content/dam/global_pdc/en/corporate/support/manuals/psp-docs/JA_PSP-3000-5.0_2_WEB.pdf',
    'iphone': 'https://www.apple.com.cn/newsroom/2026/09/apple-debuts-iphone-18-pro-and-iphone-18-pro-max/',
    'anthropic': 'https://d18rn0p25nwr6d.cloudfront.net/CIK-0002130357/1cfdcc36-855a-403f-a139-8d69028d0d5c.pdf',
}

def clean(text):
    return re.sub(r'\s+', ' ', text).strip()

def article(key, raw):
    root = html.fromstring(raw, parser=html.HTMLParser(encoding='utf-8', no_network=True))
    if key=='iphone':
        parts=root.xpath('//article//*[self::h1 or self::h2 or self::h3 or @class="pagebody-copy" or self::li[ancestor::ul[contains(@class,"pagebody")]]]')
        text = '\n\n'.join(('# ' if part.tag.startswith('h') else '')+clean(part.text_content()) for part in parts)
        assert 'iPhone 18 Pro' in text and len(text)>1800
        return text

def main():
    output=Path(sys.argv[1])
    output.mkdir(parents=True,exist_ok=True)
    manifest={}
    for name,url in SOURCES.items():
        try:
            path=output/(name+'.raw')
            if not path.is_file():
                subprocess.run(['curl','--proto','=https','-fsSL','--max-time','75','--retry','1','-A',
                    'GalEverything document tests (https://github.com/FoxBai/gal-everything)',url,'-o',str(path)],check=True)
            data=path.read_bytes()
            if name=='iphone':
                payload=article(name,data).encode('utf-8')
                filename=name+'.txt'
            else:
                assert data.startswith(b'%PDF')
                filename=name+'.pdf'
                payload=data
            (output/filename).write_bytes(payload)
            manifest[name]=dict(url=url,bytes=len(payload),sha256=hashlib.sha256(payload).hexdigest())
            print(name,manifest[name],flush=True)
        except Exception as exc:
            print(name,'unavailable',str(exc),flush=True)
            manifest[name]={'url':url,'unavailable':True}
    (output/'sources.json').write_text(json.dumps(manifest),encoding='utf-8')

if __name__=='__main__':
    main()
