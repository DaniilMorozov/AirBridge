#!/usr/bin/env python3
"""Puts Words.T(...) round the texts of i18n/keys.json in the Windows sources: tools/i18n/wrap_cs.py (safe to run again)."""
import glob, io, json, re, sys
def norm(s): return re.sub(r'\b([Tt])his (PC|Mac|iPhone)\b', r'\1his computer', s).rstrip('.…').strip().lower()
keys = {norm(k) for k in json.load(io.open('i18n/keys.json', encoding='utf-8'))}
SKIP = re.compile(r'/obj/|/bin/|Words\.cs|LinkDebug|/Net/Log|Protocol\.cs|UpdateList|ClipboardMedia|PhoneMirrorLogic\.cs:W|WfdLegacy|Pairing\.cs|DragSend')
LINE = re.compile(r'\b20\d, |\.Replace\(|appendingPathComponent|Log\.|Debug\.|\bconst\b|case "|== "|!= "|StartsWith\("|EndsWith\("|Contains\("|GetProperty\("|\["|^\s*//|^\s*\[|FindResource|St\("|Res\("|Words\.T|SetName\(|is "|or "')
def literal(s, i):
    """The literal starting at s[i] == '"' (or after $): (end, key, args)."""
    interp = i > 0 and s[i-1] == '$'; j = i + 1; key = ''; args = []
    while j < len(s) and s[j] != '"':
        c = s[j]
        if c == '\\': key += {'n': '\n', '"': '"', '\\': '\\', 't': '\t'}.get(s[j+1], s[j:j+2]); j += 2; continue
        if interp and c in '{}' and s[j+1:j+2] == c: key += c; j += 2; continue
        if interp and c == '{':
            d = 1; k = j + 1; q = False
            while k < len(s) and d:
                if s[k] == '"': q = not q
                elif not q: d += (s[k] == '{') - (s[k] == '}')
                k += 1
            args.append(s[j+1:k-1]); key += '{%d}' % (len(args)-1); j = k; continue
        key += c; j += 1
    return j, key, args
def arg(a):
    # an alignment or format ({x:0.0}) has to stay an interpolated piece
    depth = 0
    for i, c in enumerate(a):
        depth += (c in '([<') - (c in ')]>')
        if c == ':' and depth == 0 and '?' not in a[:i]: return '$"{' + a + '}"'
        if c == '"': break
    return a.strip()
n = 0
for f in glob.glob('windows/AirBridge/**/*.cs', recursive=True):
    if SKIP.search(f): continue
    raw = open(f, 'rb').read(); bom = raw[:3] == b'\xef\xbb\xbf'; s = raw.decode('utf-8-sig'); out = []
    for line in s.split('\n'):
        if LINE.search(line) and 'AutomationProperties.SetName(' not in line: out.append(line); continue
        i = 0; r = ''
        while i < len(line):
            if line[i] == "'" and line[i+2:i+3] == "'": r += line[i:i+3]; i += 3; continue
            if line[i] != '"': r += line[i]; i += 1; continue
            if i and line[i-1] == '@': # verbatim: leave
                e = line.find('"', i+1); e = len(line) if e < 0 else e; r += line[i:e+1]; i = e + 1; continue
            e, key, args = literal(line, i); lit = line[i:e+1]; d = i > 0 and line[i-1] == '$'
            lead = key[:len(key)-len(key.lstrip())]; tail = key[len(key.rstrip()):]
            if norm(key) in keys and not lead and not tail and not re.fullmatch('[a-z_]+|AirBridge Transfers', key) and not r.endswith('Words.T('):
                if d: r = r[:-1]
                esc = key.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n')
                r += 'Words.T("' + esc + '"' + ''.join(', ' + arg(a) for a in args) + ')'; n += 1
            else: r += lit
            i = e + 1
        out.append(r)
    t = '\n'.join(out)
    if t != s: open(f, 'w', encoding='utf-8-sig' if bom else 'utf-8', newline='').write(t)
from html import unescape, escape
for f in glob.glob('windows/AirBridge/**/*.xaml', recursive=True):
    if SKIP.search(f): continue
    raw = open(f, 'rb').read(); bom = raw[:3] == b'\xef\xbb\xbf'; s = raw.decode('utf-8-sig')
    def sub(m):
        global n
        k = unescape(m.group(2))
        if norm(k) not in keys: return m.group(0)
        n += 1
        return m.group(1) + '="{w:T \'' + escape(k.replace('\\', '\\\\').replace("'", "\\'"), quote=False).replace('"', '&quot;') + '\'}"'
    t = re.sub(r'\b(Text|Content|ToolTip|Title|Header|AutomationProperties\.Name)="([^"{][^"]*)"', sub, s)
    if t != s:
        if 'xmlns:w=' not in t: t = t.replace('xmlns:x=', 'xmlns:w="clr-namespace:AirBridge"\n        xmlns:x=', 1)
        open(f, 'w', encoding='utf-8-sig' if bom else 'utf-8', newline='').write(t)
print(n, 'texts')
