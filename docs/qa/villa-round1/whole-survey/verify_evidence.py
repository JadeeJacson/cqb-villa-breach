import sys,zipfile,json,hashlib
for name in sys.argv[1:]:
 with zipfile.ZipFile(name) as z:
  m=json.loads(z.read("MANIFEST.json"))
  assert len(z.namelist())==len(m)+1
  for x in m:
   assert not x["path"].startswith("/") and ".." not in x["path"].split("/")
   b=z.read(x["path"]);assert len(b)==x["bytes"] and hashlib.sha256(b).hexdigest()==x["sha256"]
  print(name,len(m),"payloads verified")
