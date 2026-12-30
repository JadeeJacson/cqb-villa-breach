import json,sys
branch,msg=sys.argv[1],sys.argv[2]; files=sys.argv[3:]
out={"owner":"JadeeJacson","repo":"cqb-villa-breach","branch":branch,"message":msg,
 "files":[{"path":f,"content":open('/data/repo/'+f,encoding='utf-8').read()} for f in files]}
json.dump(out,open('/data/push.json','w'),ensure_ascii=False)
print(len(files),'files',sum(len(x['content']) for x in out['files']),'chars')
