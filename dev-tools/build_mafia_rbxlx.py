import sys, pathlib
from xml.sax.saxutils import escape
root = pathlib.Path(sys.argv[1]); out = pathlib.Path(sys.argv[2]); src = root / "src"
ref = [0]
def nref():
    ref[0] += 1
    return f"RBX{ref[0]:08X}"
def script(cls, name, path):
    code = path.read_text(encoding="utf-8")
    assert "]]>" not in code
    return (f'<Item class="{cls}" referent="{nref()}"><Properties>'
            f'<string name="Name">{escape(name)}</string>'
            f'<ProtectedString name="Source"><![CDATA[{code}]]></ProtectedString>'
            f'</Properties></Item>')
def service(cls, children):
    return (f'<Item class="{cls}" referent="{nref()}"><Properties>'
            f'<string name="Name">{cls}</string></Properties>{"".join(children)}</Item>')
# 照明は「Future」（街灯や看板の光が影を落とす）。スクリプトからは変えられないのでプレイスファイルで設定する
lighting = (f'<Item class="Lighting" referent="{nref()}"><Properties>'
            '<string name="Name">Lighting</string><token name="Technology">4</token>'
            '</Properties></Item>')
body = [
    lighting,
    service("ReplicatedStorage", [script("ModuleScript", "MafiaConfig", src/"ReplicatedStorage/MafiaConfig.lua")]),
    service("ServerScriptService", [
        script("ModuleScript", "MafiaWorld", src/"ServerScriptService/MafiaWorld.lua"),
        script("ModuleScript", "MafiaLooks", src/"ServerScriptService/MafiaLooks.lua"),
        script("Script", "MafiaServer", src/"ServerScriptService/MafiaServer.server.lua")]),
    service("StarterPlayer", [service("StarterPlayerScripts", [
        script("LocalScript", "MafiaClient", src/"StarterPlayerScripts/MafiaClient.client.lua")])]),
]
xml = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
       'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
       'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
       + "".join(body) + '</roblox>')
out.write_text(xml, encoding="utf-8")
print("wrote", out, len(xml), "bytes")
