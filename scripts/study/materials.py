"""Download public originals into the disposable test workspace. Do not publish document contents."""
import hashlib, json, os, re, subprocess, sys
from pathlib import Path
from lxml import html

SOURCES = {
    'chemistry24': 'https://www.nature.com/articles/s41586-021-03819-2.pdf',
    'physics25': 'https://zenodo.org/records/1233847/files/article.pdf',
    'medicine26': 'https://www.nature.com/articles/nn1525.pdf',
    'attention': 'https://arxiv.org/pdf/1706.03762',
    'psp': 'https://www.playstation.com/content/dam/global_pdc/en/corporate/support/manuals/psp-docs/JA_PSP-3000-5.0_2_WEB.pdf',
    'iphone': 'https://www.apple.com.cn/newsroom/2026/09/apple-debuts-iphone-18-pro-and-iphone-18-pro-max/',
    'filing': 'https://d18rn0p25nwr6d.cloudfront.net/CIK-0002130357/fc74bbe5-3795-4e9a-84b0-c1a6da5e9e0a.html',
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
    pages = root.xpath('//div[contains(@style,"content-visibility:auto") and contains(@style,"--justify")]')
    assert len(pages)>400 and 'Anthropic' in pages[0].text_content()
    # Preserve the filing's own pagination, including illustrations with no text layer.
    def block(page):
        return '\n'.join(clean(p.text_content()) for p in page.xpath('.//div[not(descendant::div)]') if clean(p.text_content()))
    text='\f'.join(map(block,pages))
    assert len(text)>1000000 and '980,000,000' in text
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
                    'GalEverything Research (https://github.com/FoxBai/gal-everything/issues)',url,'-o',str(path)],check=True)
            data=path.read_bytes()
            if name in ['iphone','filing']:
                payload=article(name,data).encode('utf-8')
                if name=='filing':
                    # Independently extracted from EDGAR accession 0001628280-26-074944.
                    assert hashlib.sha256(payload).hexdigest()=='8f08b4bfee01160274daf4270a3a1cb3020a9b7b3191b2c87fb4ed0a29a3c037'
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
