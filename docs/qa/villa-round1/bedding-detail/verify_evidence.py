#!/usr/bin/env python3
import hashlib,json,sys,zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
 m=json.loads(z.read("SHA256.json"))
 for p,h in m.items():
  if hashlib.sha256(z.read(p)).hexdigest()!=h:raise SystemExit("BAD: "+p)
 print("Verified",len(m),"files;",sum(p.endswith(".png") for p in m),"raw PNG. Incremental evidence, not full project.")
