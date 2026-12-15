import json, sys
d = json.load(open(sys.argv[1]))
out = ["return {classes={"]
def q(s): return '"' + s.replace('\\','\\\\').replace('"','\\"') + '"'
for c in d['Classes']:
    tags = c.get('Tags', []) or []
    mem = []
    for m in c['Members']:
        mt = m['MemberType']
        mtags = m.get('Tags', []) or []
        sec = m.get('Security', 'None')
        if isinstance(sec, dict):
            rsec, wsec = sec.get('Read','None'), sec.get('Write','None')
        else:
            rsec = wsec = sec
        flags = ''
        if 'ReadOnly' in mtags: flags += 'R'
        if 'NotScriptable' in mtags: flags += 'N'
        if 'Deprecated' in mtags: flags += 'D'
        if rsec not in ('None',): flags += 'S'   # cannot read from game scripts
        if wsec not in ('None',): flags += 'W'
        vt = ''
        if mt == 'Property':
            v = m['ValueType']; vt = v['Category'] + ':' + v['Name']
        out.append(f'')
        mem.append(f'[{q(m["Name"])}]={q(mt[0] + "|" + flags + "|" + vt)}')
    ctags = ''.join(['C' if 'NotCreatable' in tags else '', 'S' if 'Service' in tags else ''])
    out.append(f'[{q(c["Name"])}]={{s={q(c["Superclass"])},t={q(ctags)},m={{' + ','.join(mem) + '}},')
out = [x for x in out if x]
out.append('},enums={')
for e in d['Enums']:
    items = ','.join(f'[{q(i["Name"])}]={i["Value"]}' for i in e['Items'])
    out.append(f'[{q(e["Name"])}]={{{items}}},')
out.append('}}')
open(sys.argv[2], 'w').write('\n'.join(out))
