#!/usr/bin/env python3
"""Every text the apps look up, one spelling for each: "This PC", "this Mac" and "this computer" are one, so are "Send Files…" and
"Send files". Writes i18n/keys.json; i18n/<language>.json has to have a line for each: tools/i18n/collect.py"""
import glob, io, json, os, re
from html import unescape
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
def norm(s):
    s = re.sub(r'\b([Tt])his (PC|Mac|iPhone)\b', r'\1his computer', s)
    return s.rstrip('.…').strip().lower()
def lit(s): return json.loads('"' + s.replace("\\'", "'").replace('\t', '\\t') + '"')
STR = r'"((?:[^"\\]|\\.)*)"'
# AirWeb's page: T("…") in its script, and the elements marked data-w (the host's name in them is {0}) and data-wl. build.py fills
# every app's copy from this one.
PAGE = 'android/app/src/main/assets/airweb.html'
def web_texts(page):
    out = [lit(m.group(1)) for m in re.finditer(r'\bT\(\s*' + STR, page)]
    out += [unescape(re.sub(r'<span class="pname">.*?</span>', '{0}', m.group(2))) for m in re.finditer(r'<(\w+)(?: [^<>]*)? data-w>(.*?)</\1>', page)]
    out += [unescape(m.group(1)) for m in re.finditer(r' data-wl (?:alt|aria-label)="([^"]*)"', page)]
    return sorted(set(out))

def main():
    used = {}
    def add(t):
        if re.search(r'[A-Za-z]{2}|\{0\} ?[hmsd]\b', t): used.setdefault(norm(t), t)
    for pat, files in (
        (r'Words\.T\(\s*' + STR, glob.glob('windows/AirBridge/**/*.cs', recursive=True)),
        (r'\btr\(\s*' + STR, [f for d in ('macOS/AirBridge', 'macOS/Widgets', 'iOS') for f in glob.glob(d + '/**/*.swift', recursive=True)]),
        (r'(?:\btr!\(|W\.t1?\()\s*' + STR, glob.glob('linux/crates/app/src/**/*.rs', recursive=True) + glob.glob('linux/crates/app/ui/*.slint'))):
        for f in files:
            if '/obj/' in f or '/bin/' in f: continue
            for m in re.finditer(pat, io.open(f, encoding='utf-8-sig').read()): add(lit(m.group(1)))
    for t in web_texts(io.open(PAGE, encoding='utf-8').read()): add(t)
    # Texts iOS and macOS look up by themselves (permission questions, Siri, the Services menu): build.py writes them as .strings files.
    for t in json.load(io.open('i18n/apple.json', encoding='utf-8')).values():
        for v in t.values(): add(v)
    for f in glob.glob('windows/AirBridge/**/*.xaml', recursive=True):
        for m in re.finditer(r"\{w:T '((?:[^'\\]|\\.)*)'\}", io.open(f, encoding='utf-8-sig').read()): add(unescape(m.group(1)).replace("\\'", "'").replace('\\\\', '\\'))
    # Lists looked up later: the Mac's filter names, the Linux tips, guide and screen time line, and what its other crates say.
    for t in ('Starts With', 'Ends With', 'Contains'): add(t)
    for f in ('tips', 'setup', 'screentime', 'words'):
        s = io.open(f'linux/crates/app/src/{f}.rs', encoding='utf-8').read()
        if f == 'tips': s = s[s.index('const TOPICS'):s.index('fn keys(')]
        if f == 'words': s = s[s.index('const SAID'):s.index('/// Such a message')]
        s = s[:s.find('#[cfg(test)]')] if '#[cfg(test)]' in s else s
        for l in s.split('\n'):
            if l.strip().startswith('//') or (f == 'screentime' and '=> "' not in l): continue
            for k in re.findall(STR, l):
                if re.search(r'[a-z]{2}', k) and not re.fullmatch(r"[\w⌘⌥⌫←↑↓|/ −+]*(Ctrl|Super|Esc|Alt|Shift|esc|tab|space|right⌘|Vol|F1)[\w⌘⌥⌫←↑↓|/ −+]*", k): add(lit(k))
    used = {k: v for k, v in used.items() if k}
    json.dump(sorted(used.values(), key=str.lower), io.open('i18n/keys.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    for f in sorted(glob.glob('i18n/??.json')):
        d = {norm(k): v for k, v in json.load(io.open(f, encoding='utf-8')).items()}
        out = {v: d[k] for k, v in sorted(used.items()) if k in d}
        json.dump(out, io.open(f, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
        print(os.path.basename(f)[:2], len(out), 'of', len(used))

if __name__ == '__main__': main()
