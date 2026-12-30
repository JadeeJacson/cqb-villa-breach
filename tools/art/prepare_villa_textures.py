#!/usr/bin/env python3
"""Fetch hash-checked CC0 source maps and create bounded reusable PBR derivatives.

python tools/art/prepare_villa_textures.py --cache /path/outside/project
The source manifest is committed, JPEG cache files are not. Blender packs the
processed images into its editable generated source and material-library glTFs.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import urllib.request
from PIL import Image, ImageOps, ImageEnhance

ROOT = Path(__file__).resolve().parents[2]
UA = 'cqb-villa-breach-art-pipeline/1.0 (CC0 asset preparation)'
ASSETS = {
    'oak': ('wood_floor', 'Diffuse', 'original'),
    'walnut': ('fine_grained_wood', 'Diffuse', 'maintained_wood'),
    'linen': ('rough_linen', 'Diffuse', 'neutral_weave'),
    'stone': ('marble_01', 'Diffuse', 'original'),
    'plaster': ('plastered_wall_03', 'Diffuse', 'subtle_mineral'),
}

def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()

def get(url: str) -> bytes:
    req = urllib.request.Request(url, headers={'User-Agent': UA, 'Accept': '*/*'})
    with urllib.request.urlopen(req, timeout=90) as response:
        return response.read()

def prepare(cache: Path, offline: bool = False) -> dict:
    cache.mkdir(parents=True, exist_ok=True)
    originals, processed = cache / 'originals', cache / 'processed'
    originals.mkdir(exist_ok=True)
    processed.mkdir(exist_ok=True)
    records = []
    for family, (asset, color_key, treatment) in ASSETS.items():
        meta_path = cache / f'{asset}-files.json'
        if not meta_path.exists():
            if offline:
                raise ValueError(f'missing metadata: {meta_path}')
            meta_path.write_bytes(get('https://api.polyhaven.com/files/' + asset))
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
        for role, key in [('color', color_key), ('normal', 'nor_gl'), ('orm', 'arm')]:
            info = meta[key]['1k']['jpg']
            source = originals / f'{asset}-{role}.jpg'
            if not source.exists():
                if offline:
                    raise ValueError(f'missing source: {source}')
                source.write_bytes(get(info['url']))
            raw = source.read_bytes()
            if hashlib.md5(raw).hexdigest() != info['md5'] or len(raw) != info['size']:
                raise ValueError('source checksum/length mismatch: ' + str(source))
            image = Image.open(source).convert('RGB')
            dimensions = 1024 if role == 'color' else 512
            image = image.resize((dimensions, dimensions), Image.Resampling.LANCZOS)
            if role == 'color' and treatment == 'neutral_weave':
                # Remove the source's blue dye without painting out its actual weave.
                gray = ImageOps.grayscale(image)
                gray = ImageOps.autocontrast(gray, cutoff=1)
                gray = gray.point(lambda x: round(182 + x * 0.20))
                image = Image.merge('RGB', (gray, gray, gray))
            elif role == 'color' and treatment == 'subtle_mineral':
                gray = ImageOps.grayscale(image)
                gray = gray.point(lambda x: round(212 + x * 0.12))
                image = Image.merge('RGB', (gray, gray, gray))
            elif role == 'color' and treatment == 'maintained_wood':
                image = ImageEnhance.Contrast(image).enhance(.62)
                image = ImageEnhance.Brightness(image).enhance(1.30)
            output = processed / f'{family}_{role}.jpg'
            image.save(output, quality=87 if role == 'color' else 84, subsampling=0, optimize=True)
            data = output.read_bytes()
            records.append({
                'family': family, 'role': role, 'asset_id': asset,
                'asset_url': 'https://polyhaven.com/a/' + asset, 'license': 'CC0-1.0',
                'source_url': info['url'], 'source_md5': info['md5'],
                'source_sha256': sha(raw), 'source_bytes': len(raw),
                'processed_file': output.name, 'processed_sha256': sha(data),
                'processed_bytes': len(data), 'dimensions': [dimensions, dimensions],
                'jpeg_quality': 87 if role == 'color' else 84, 'jpeg_subsampling': 0,
                'color_treatment': treatment if role == 'color' else 'original_linear_channels',
                'normal_convention': 'OpenGL' if role == 'normal' else None,
                'orm_channels': 'R=occlusion G=roughness B=metallic' if role == 'orm' else None,
            })
    manifest = {'version': 1, 'license_authority': 'https://polyhaven.com/license',
                'source_policy': 'Actual asset maps only; website examples and logos excluded.',
                'pillow_version': Image.__version__, 'maps': records}
    (ROOT / 'data/art/villa_texture_sources.json').write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
    return manifest

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cache', required=True, type=Path)
    parser.add_argument('--offline', action='store_true')
    args = parser.parse_args()
    result = prepare(args.cache.resolve(), args.offline)
    print('VILLA_TEXTURES_OK maps=%d processed_bytes=%d' %
          (len(result['maps']), sum(m['processed_bytes'] for m in result['maps'])))
