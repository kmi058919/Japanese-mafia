import sys, pathlib
sim = pathlib.Path(__file__).parent
proj = pathlib.Path(sys.argv[1]); harness = pathlib.Path(sys.argv[2]); out = pathlib.Path(sys.argv[3])
api = (sim/'apidata.luau').read_text()
mock = (sim/'mock.luau').read_text()
scripts = [
  ("ModuleScript","MafiaConfig","ReplicatedStorage","src/ReplicatedStorage/MafiaConfig.lua"),
  ("ModuleScript","MafiaWorld","ServerScriptService","src/ServerScriptService/MafiaWorld.lua"),
  ("ModuleScript","MafiaLooks","ServerScriptService","src/ServerScriptService/MafiaLooks.lua"),
  ("Script","MafiaServer","ServerScriptService","src/ServerScriptService/MafiaServer.server.lua"),
  ("LocalScript","MafiaClient","StarterPlayerScripts","src/StarterPlayerScripts/MafiaClient.client.lua"),
]
extra = sorted((proj/'src').rglob('*.lua'))
known = {s[3] for s in scripts}
for f in extra:
    rel = str(f.relative_to(proj))
    if rel not in known:
        parent = f.parent.name
        name = f.name.split('.')[0]
        cls = "Script" if f.name.endswith('.server.lua') else "LocalScript" if f.name.endswith('.client.lua') else "ModuleScript"
        scripts.append((cls, name, parent, rel))
parts = ["local __API = (function()\n" + api + "\nend)()\n", "do\n", mock, "\n"]
parts.append('local __S = {}\nlocal __parents = {}\n')
parts.append('__parents.ReplicatedStorage = game:GetService("ReplicatedStorage")\n__parents.ServerScriptService = game:GetService("ServerScriptService")\n')
parts.append('local __SP = game:GetService("StarterPlayer")\n__parents.StarterPlayerScripts = makeInstance("StarterPlayerScripts", nil, true)\nD[__parents.StarterPlayerScripts].props.Name = "StarterPlayerScripts"\nsetParent(__parents.StarterPlayerScripts, __SP)\n')
for cls, name, parent, rel in scripts:
    code = (proj/rel).read_text()
    parts.append(f'__S.{name} = __makeScript("{cls}", "{name}", __parents.{parent}, function(script)\n{code}\nend)\n')
parts.append(harness.read_text())
parts.append("\nend\n")
out.write_text(''.join(parts))
