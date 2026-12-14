#!/usr/bin/env python3
"""Puts i18n/*.json where the four apps read them: tools/i18n/build.py

A text is looked up without its capitals, its last dot or dots, and with "this PC", "this Mac" and "this iPhone" as "this computer",
so one translation serves them all. The word for the device in the translation is the one of the system it is shown on."""
import glob, io, json, os, re
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
THIS = re.compile(r'\b([Tt])his (PC|Mac|iPhone)\b')
def norm(s): return THIS.sub(r'\1his computer', s).rstrip('.…').strip().lower()
# Texts about another device than the one they are shown on.
NAMED = {'Over Bluetooth, also when AirBridge is closed there. Turn on Reach this iPhone in AirBridge on it, then choose Pair and Allow when it asks.'}
keys = json.load(io.open('i18n/keys.json', encoding='utf-8')); lists = {}
for f in sorted(glob.glob('i18n/??.json')):
    l = os.path.basename(f)[:2]; lists[l] = json.load(io.open(f, encoding='utf-8'))
    print(l, len(lists[l]), 'texts,', len([k for k in keys if k not in lists[l]]), 'missing')
# The ending right after the device, after PC (a vowel) and after Mac and iPhone. Longer ones first.
ENDINGS = {'bn': [('-র', '-এর'), ('-তেই', '-এই'), ('-তেও', '-এও'), ('-তে', '-এ')],
           'te': [('ని', 'ను'), ('కి', 'కు')],
           'kn': [(' ಯಲ್ಲಿದೆ', ' ನಲ್ಲಿದೆ'), (' ಯಲ್ಲಿ', ' ನಲ್ಲಿ'), (' ಯಲ್ಲೇ', ' ನಲ್ಲೇ'), (' ಯಲ್ಲೂ', ' ನಲ್ಲೂ'), (' ಯಿಂದಲೇ', ' ನಿಂದಲೇ'), (' ಯಿಂದ', ' ನಿಂದ'), (' ಯಂತಹ', ' ನಂತಹ'), (' ಯವು', ' ನವು'), (' ಯ', ' ನ')]}
# Endings written after a Latin word or a name stay on its line.
GLUE = {'ta': 'க்கு|இல்|இலு|இலி|இலே|இன்|ஐ|ஆல்|உடன்|களு|களி', 'kn': 'ನಲ್ಲ|ಯಲ್ಲ|ನಿಂದ|ಯಿಂದ|ನ(?= )|ಯ(?= )|ಗೆ|ಅನ್ನು|ಗಳ|ಗಾಗಿ', 'mr': 'ला(?= )|चा(?!ल)|ची|चे|च्या|ने(?= )|वर|शी|मध्ये'}
def glue(lang, t): return re.sub(r'([A-Za-z0-9}]) (?=' + GLUE[lang] + ')', '\\1\u00a0', t) if lang in GLUE else t
def here(lang, k, t, device):
    this = THIS.search(k)
    if not this or k in NAMED: return t
    # In a text that names another device too ("When a Mac controls this PC") only the word after "this" changes.
    word = this.group(2) if len(set(re.findall(r'\b(PC|Mac|iPhone)\b', k))) > 1 else 'PC|Mac|iPhone'
    t = re.sub(r'(?<![A-Za-z])(' + word + r')(?=s?(?![A-Za-z]))', device, t)
    if lang == 'fr': t = re.sub(r'\b([Cc])et? (?=PC|Mac)', r'\1e ', re.sub(r'\b([Cc])e (?=iPhone)', r'\1et ', t))
    if lang == 'de' and device == 'iPhone': t = re.sub(r'\b([Dd])iese[rn] (?=iPhone(?!s))', r'\1ieses ', t)
    elif lang == 'de':
        t = re.sub(r'\b(wie dies|Dies)es (?=(?:PC|Mac)(?!s))(?!\S+ erreichen)', r'\1er ', t)
        t = re.sub(r'\b([Dd])ieses (?=(?:PC|Mac)(?!s))', r'\1iesen ', t)
    for pc, other in ENDINGS.get(lang, []):
        old, new = (other, pc) if device == 'PC' else (pc, other)
        t = re.sub('(?<![A-Za-z])' + device + old + '(?![\u0900-\u0963\u0966-\u0d7f])', device + new, t)
    if lang == 'es': t = re.sub(r'\b([Ee])ste (?=PC|Mac)', r'\1sta ', re.sub(r'\b([Ee])sta (?=iPhone)', r'\1ste ', t))
    return t
for out, device in (('windows/AirBridge/Words.json', 'PC'), ('macOS/AirBridge/Language/Words.json', 'Mac'), ('iOS/Common/Language/Words.json', 'iPhone'), ('linux/crates/app/assets/words.json', 'PC')):
    all_ = {l: {norm(k): glue(l, here(l, k, t, device)) for k, t in d.items()} for l, d in lists.items()}
    json.dump(all_, io.open(out, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'), sort_keys=True)
