import json,glob,os,subprocess,sys,concurrent.futures as cf
root='/data/repo'
urls={}
for f in sorted(glob.glob('/data/.agent-service/files/*/tool-result*'),key=os.path.getmtime):
    try: d=json.load(open(f))
    except Exception: continue
    for c in d.get('content',[]):
        if c.get('type')!='text': continue
        try: arr=json.loads(c['text'])
        except Exception: continue
        if not isinstance(arr,list): continue
        for e in arr:
            if isinstance(e,dict) and e.get('download_url') and e.get('path'):
                urls[e['path']]=e['download_url']
dirs=set()
def get(p):
    dst=os.path.join(root,p)
    if os.path.exists(dst) and os.path.getsize(dst)>0: return p,'skip'
    os.makedirs(os.path.dirname(dst),exist_ok=True)
    r=subprocess.run(['curl','-sfL','-o',dst,urls[p]])
    return p,('ok' if r.returncode==0 else 'FAIL')
with cf.ThreadPoolExecutor(16) as ex:
    res=list(ex.map(get,sorted(urls)))
fails=[p for p,s in res if s=='FAIL']
print(len(urls),'urls; fails',len(fails)); print('\n'.join(fails[:20]))
