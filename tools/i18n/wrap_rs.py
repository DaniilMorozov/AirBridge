#!/usr/bin/env python3
"""Puts tr!(...) round the texts the Linux app's Rust code shows: tools/i18n/wrap_rs.py (safe to run again). The windows' own
texts are written with W.t(...) in ui/*.slint. Every text found in either is added to i18n/keys.json."""
import glob, io, json, re
FILES = ['ui/mod', 'ui/guide', 'update', 'viewer', 'xfer', 'service', 'notif', 'callaudio', 'state', 'screentime', 'mirror', 'deskshare', 'iphone', 'widgets']
LINE = re.compile(r'eprintln!|println!|assert|^\s*//|tr!\(|json!|\.arg|Command::new|env::var|=> "[a-z]|== "|include_|expect\(|"AirBridge"|item\(|caller\(|starts_with|demo|Some\("[a-z]|panic!')
out = set()
for name in FILES:
    f = f'linux/crates/app/src/{name}.rs'; s = io.open(f, encoding='utf-8').read()
    cut = s.find('#[cfg(test)]'); body, tests = (s, '') if cut < 0 else (s[:cut], s[cut:])
    lines = []
    for line in body.split('\n'):
        if not LINE.search(line):
            # format!("A {x} b {}", y) with words in it
            def fmt(m):
                t = m.group(1)
                if not re.search(r'[A-Z][a-z]+ ?[a-z ]|[a-z]{3,} ', re.sub(r'\{[^}]*\}', '', t)) or ':.' in t: return m.group(0)
                args = [a for a in (m.group(2) or '').split(', ') if a]; given = iter(re.findall(r', ((?:[^,()]|\([^()]*(?:\([^()]*\)[^()]*)*\))+)', m.group(2) or '')); names = []
                def hole(h):
                    n = h.group(1); names.append(n if n else next(given)); return '{%d}' % (len(names) - 1)
                k = re.sub(r'\{([a-z_]*)\}', hole, t)
                return 'tr!("' + k + '"' + ''.join(', ' + n.strip() for n in names) + ')'
            line = re.sub(r'format!\("((?:[^"\\]|\\.)*)"((?:, (?:[^,()]|\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\))+)*)\)', fmt, line)
            line = re.sub(r'(?<![!\w(])"([A-Z][^"{}\\]*[a-z.)][^"{}\\]*)"(\.into\(\)|\.to_string\(\))', r'tr!("\1")\2', line)
            line = re.sub(r'\("([A-Z][a-z][^"{}\\]*)"(\.into\(\)|\.to_string\(\))\)', r'(tr!("\1")\2)', line)
        lines.append(line)
    t = '\n'.join(lines) + tests
    if t != s: io.open(f, 'w', encoding='utf-8').write(t)
for f in glob.glob('linux/crates/app/src/**/*.rs', recursive=True) + glob.glob('linux/crates/app/ui/*.slint'):
    for m in re.finditer(r'(?:tr!\(|W\.t1?\()\s*"((?:[^"\\]|\\.)*)"', io.open(f, encoding='utf-8').read()): out.add(json.loads('"' + m.group(1) + '"') if "\\'" not in m.group(1) else m.group(1))
# what lists hold and is looked up later (the tips, the guide)
for f, pat in (('tips', r'"((?:[^"\\]|\\.)*)"'), ('setup', r'"((?:[^"\\]|\\.)*)"'), ('screentime', r'=> "((?:[^"\\]|\\.)*)"')):
    s = io.open(f'linux/crates/app/src/{f}.rs', encoding='utf-8').read(); s = s[:s.find('#[cfg(test)]')] if '#[cfg(test)]' in s else s
    if f == 'tips': s = s[s.index('const TOPICS'):s.index('fn keys(')]
    for k in re.findall(pat, '\n'.join(l for l in s.split('\n') if not l.strip().startswith('//'))):
        if re.search(r'[a-z]{2}', k) and not re.fullmatch(r'[\w⌘⌥⌫←↑↓|/ −+]*(Ctrl|Super|Esc|Alt|Shift|esc|tab|space|right⌘|Vol)[\w⌘⌥⌫←↑↓|/ −+]*', k): out.add(k)
keys = json.load(io.open('i18n/keys.json', encoding='utf-8'))
new = sorted(out - set(keys)); json.dump(sorted(set(keys) | out), io.open('i18n/keys.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
print(len(out), 'texts,', len(new), 'new'); io.open('/tmp/i18n-new.txt', 'w', encoding='utf-8').write('\n'.join(new))
