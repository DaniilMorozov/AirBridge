#!/usr/bin/env python3
"""Puts tr(...) round the texts of i18n/keys.json in the Mac's and the iPhone's sources: tools/i18n/wrap_swift.py (safe to run again)."""
import glob, io, json, re
def norm(s): return re.sub(r'\b([Tt])his (PC|Mac|iPhone)\b', r'\1his computer', s).rstrip('.…').strip().lower()
keys = {norm(k) for k in json.load(io.open('i18n/keys.json', encoding='utf-8'))}
SKIP = re.compile(r'/Language/|/Tests/|Intents?\.swift|AppShortcut|LagProbe|MacUsageHistory|UpdateList|Protocol\.swift|MacInputSimulator|KeyMap|AirBridgeApp\+Debug|iOS/Widgets/|macOS/Widgets/|NotificationCenterAX')
LINE = re.compile(r'\b20\d, |\.Replace\(|appendingPathComponent|case \w+ = "|NSLog|InputLog|\.log\(|^\s*//|case "|== "|!= "|forKey|UserDefaults|AppStorage|LocalizedStringResource|IntentDescription|hasPrefix|hasSuffix|contains\("|\["|static let [a-zA-Z]+ = "|Window\("|#Preview|@Parameter|Summary\(|AttributedString|identifier:|withIdentifier|userInfo|print\(|fatalError|replacingOccurrences|LAContext')
def literal(s, i):
    j = i + 1; key = ''; args = []
    while j < len(s) and s[j] != '"':
        c = s[j]
        if c == '\\' and s[j+1:j+2] == '(':
            d = 1; k = j + 2; q = False
            while k < len(s) and d:
                if s[k] == '"' and s[k-1] != '\\': q = not q
                elif not q: d += (s[k] == '(') - (s[k] == ')')
                k += 1
            args.append(s[j+2:k-1]); key += '{%d}' % (len(args)-1); j = k; continue
        if c == '\\': key += {'n': '\n', '"': '"', '\\': '\\'}.get(s[j+1], s[j:j+2]); j += 2; continue
        key += c; j += 1
    return j, key, args
n = 0
for f in [*glob.glob('macOS/AirBridge/**/*.swift', recursive=True), *glob.glob('iOS/AirBridge/**/*.swift', recursive=True), *(f for d in ('Shared', 'Keyboard', 'Share', 'Widgets', 'Common') for f in glob.glob(f'iOS/{d}/**/*.swift', recursive=True))]:
    if SKIP.search(f): continue
    s = io.open(f, encoding='utf-8').read(); out = []; multi = False
    for line in s.split('\n'):
        if line.count('"""') % 2: multi = not multi; out.append(line); continue
        if multi or LINE.search(line): out.append(line); continue
        i = 0; r = ''
        while i < len(line):
            if line[i:i+2] == '//' : r += line[i:]; break
            if line[i] != '"': r += line[i]; i += 1; continue
            e, key, args = literal(line, i); lit = line[i:e+1]
            if norm(key) in keys and re.search('[A-Z]', key[:1]) and key not in ('HOME', 'AirBridge Transfers') and not r.endswith('tr(') and not r.rstrip().endswith('systemName:') and not r.rstrip().endswith('systemImage:'):
                esc = key.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n')
                r += 'tr("' + esc + '"' + ''.join(', ' + a.strip() for a in args) + ')'; n += 1
            else: r += lit
            i = e + 1
        out.append(r)
    t = '\n'.join(out)
    if t != s: io.open(f, 'w', encoding='utf-8').write(t)
print(n, 'texts')
