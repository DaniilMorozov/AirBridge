#!/usr/bin/env python3
"""Puts i18n/*.json where the Mac, iPhone and Linux apps read them (Windows takes them from i18n itself): tools/i18n/build.py"""
import glob, io, json, os
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
keys = json.load(io.open('i18n/keys.json', encoding='utf-8'))
all_ = {}
for f in sorted(glob.glob('i18n/??.json')):
    d = json.load(io.open(f, encoding='utf-8')); l = os.path.basename(f)[:2]; all_[l] = d
    missing = [k for k in keys if k not in d]; print(l, len(d), 'texts,', len(missing), 'missing')
for out in ('macOS/AirBridge/Language/Words.json', 'iOS/Common/Language/Words.json', 'linux/crates/app/assets/words.json'):
    json.dump(all_, io.open(out, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'), sort_keys=True)
