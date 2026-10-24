#!/usr/bin/env python3
"""Recover the explicitly encoded JPEG review archive; not original PNG captures."""
import argparse, base64, hashlib, io, json, pathlib, zipfile
ROOT = pathlib.Path(__file__).resolve().parents[1]
def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=pathlib.Path, required=True)
    args = parser.parse_args()
    folder = ROOT / 'docs/qa/tactical-e/final'
    manifest = json.loads((folder/'render-review-manifest.json').read_text(encoding="utf-8"))
    blob = base64.b64decode((folder/manifest['archive']).read_bytes(), validate=False)
    if hashlib.sha256(blob).hexdigest() != manifest['zip_sha256']:
        parser.error('archive hash mismatch')
    args.output.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(io.BytesIO(blob)) as archive:
        if set(archive.namelist()) != set(manifest['jpeg_sha256']):
            parser.error('archive member mismatch')
        for name, expected in manifest['jpeg_sha256'].items():
            if pathlib.PurePosixPath(name).name != name:
                parser.error('unsafe archive path')
            data = archive.read(name)
            if hashlib.sha256(data).hexdigest() != expected:
                parser.error('image hash mismatch: '+name)
            (args.output/name).write_bytes(data)
    print('Recovered', len(manifest['jpeg_sha256']), 'lossy JPEG review copies:', args.output)
if __name__ == '__main__': main()
