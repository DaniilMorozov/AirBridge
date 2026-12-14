#!/usr/bin/env python3
"""Puts i18n/*.json where the four apps read them: tools/i18n/build.py

A text is looked up without its capitals, its last dot or dots, and with "this PC", "this Mac" and "this iPhone" as "this computer",
so one translation serves them all. The word for the device in the translation is the one of the system it is shown on."""
import glob, io, json, os, re
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
THIS = re.compile(r'\b([Tt])his (PC|Mac|iPhone)\b')
def norm(s): return THIS.sub(r'\1his computer', s).rstrip('.…').strip().lower()
keys = json.load(io.open('i18n/keys.json', encoding='utf-8')); lists = {}
for f in sorted(glob.glob('i18n/??.json')):
    l = os.path.basename(f)[:2]; lists[l] = json.load(io.open(f, encoding='utf-8'))
    print(l, len(lists[l]), 'texts,', len([k for k in keys if k not in lists[l]]), 'missing')
def here(lang, k, t, device):
    if not THIS.search(k): return t
    t = re.sub(r'(?<![A-Za-z])(PC|Mac|iPhone)(?=s?(?![A-Za-z]))', device, t)
    if lang == 'fr': t = re.sub(r'\b([Cc])et? (?=PC|Mac)', r'\1e ', re.sub(r'\b([Cc])e (?=iPhone)', r'\1et ', t))
    return t
for out, device in (('windows/AirBridge/Words.json', 'PC'), ('macOS/AirBridge/Language/Words.json', 'Mac'), ('iOS/Common/Language/Words.json', 'iPhone'), ('linux/crates/app/assets/words.json', 'PC')):
    all_ = {l: {norm(k): here(l, k, t, device) for k, t in d.items()} for l, d in lists.items()}
    json.dump(all_, io.open(out, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'), sort_keys=True)
