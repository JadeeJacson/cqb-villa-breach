#!/usr/bin/env python3
"""Verify the optional Notion evidence/runtime accelerator; GitHub remains authoritative."""
import hashlib,json,sys,zipfile
from pathlib import PurePosixPath
EXPECTED='6842ab93f8101c814747715d78fe8f293eae947e599bc924085c33a0e4fe33db'
if len(sys.argv)!=2:raise SystemExit('Usage: python3 verify_bundle.py path/to/M1-round1-af8eb541-evidence-and-runtime.zip')
raw=open(sys.argv[1],'rb').read()
if hashlib.sha256(raw).hexdigest()!=EXPECTED:raise SystemExit('FAIL: archive SHA256 mismatch')
with zipfile.ZipFile(sys.argv[1]) as z:
 for name in z.namelist():
  p=PurePosixPath(name)
  if p.is_absolute() or '..' in p.parts:raise SystemExit('FAIL: unsafe archive path')
 manifest=json.loads(z.read('runtime-manifest.json'))
 for name,meta in manifest.items():
  data=z.read('runtime/'+name)
  if len(data)!=meta['bytes'] or hashlib.sha256(data).hexdigest()!=meta['sha256']:raise SystemExit('FAIL: runtime '+name)
 index=json.loads(z.read('runtime/docs/qa/villa-round1/continuation/image-index.json'))
 for item in index['images']:
  data=z.read(item['path'])
  if len(data)!=item['bytes'] or hashlib.sha256(data).hexdigest()!=item['sha256']:raise SystemExit('FAIL: image '+item['path'])
print('OK: archive SHA256; %d runtime files; %d original PNGs' % (len(manifest),len(index['images'])))
