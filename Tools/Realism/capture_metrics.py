#!/usr/bin/env python3
"""Compare actual simulator receipts; never treat callback rates as device FPS."""
import argparse
import re
from pathlib import Path
from zipfile import ZipFile

STAGES = ('walking', 'parked', 'driving', 'boarding', 'alighting', 'damage', 'boss', 'collapse')


def read_receipts(archive):
    result = {}
    with ZipFile(archive) as z:
        for item in z.infolist():
            name = Path(item.filename)
            if name.suffix != '.txt' or name.stem not in STAGES:
                continue
            if name.stem in result:
                raise ValueError(f'Duplicate receipt: {name.stem}')
            if item.file_size > 65536:
                raise ValueError(f'Oversized receipt: {name.stem}')
            raw = z.read(item).decode('utf-8').strip()
            fields = dict(re.findall(r'(\w+)=([^\s]+)', raw))
            status = 'ready' if raw.startswith('ready '+name.stem) else 'failed'
            result[name.stem] = (status, fields)
    return result


def report(archive):
    receipts = read_receipts(archive)
    print(f'\n{Path(archive).name}')
    print('| scenario | status | callback FPS | samples | startup max ms | steady FPS | steady samples | steady max ms | setup ms |')
    print('|---|---|---:|---:|---:|---:|---:|---:|---:|')
    for stage in STAGES:
        status, fields = receipts.get(stage, ('missing', {}))
        keys = ('callbackFPS', 'callbackSamples', 'startupMaxMs', 'steadyFPS', 'steadySamples', 'steadyMaxMs', 'sceneSetupMs')
        print('| '+' | '.join([stage, status]+[fields.get(k,'—') for k in keys])+' |')
    print('Ready:', sum(status == 'ready' for status, _ in receipts.values()), '/ 8')
    return receipts


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('archives', nargs='+')
    args = p.parse_args()
    for archive in args.archives:
        report(archive)
    print('\nCallback metrics include simulator overhead; unequal sample counts and startup phases prevent causal speedup claims. Missing fields are not zero.')


if __name__ == '__main__':
    main()
