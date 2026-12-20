"""Build CrashYard.rbxlx (a Roblox place file) from the scripts in src/.

Usage:  python3 tools/build_place.py
"""
import os
import xml.dom.minidom

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src")
ref = [0]


def source(name):
    with open(os.path.join(SRC, name), encoding="utf-8") as f:
        s = f.read()
    assert "]]>" not in s, name + " contains ]]>"
    return s


def item(cls, name, props="", children=""):
    ref[0] += 1
    return (f'<Item class="{cls}" referent="RBX{ref[0]}"><Properties>'
            f'<string name="Name">{name}</string>{props}</Properties>{children}</Item>\n')


def script(cls, name, file):
    return item(cls, name, f'<ProtectedString name="Source"><![CDATA[{source(file)}]]></ProtectedString>')


x = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
     'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
     'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">\n')
x += item("Workspace", "Workspace", '<bool name="StreamingEnabled">false</bool>')
x += item("ReplicatedStorage", "ReplicatedStorage", "", script("ModuleScript", "CrashYardShared", "CrashYardShared.lua"))
x += item("ServerScriptService", "ServerScriptService", "", script("Script", "CrashYardServer", "CrashYardServer.server.lua"))
x += item("StarterPlayer", "StarterPlayer", "",
          item("StarterPlayerScripts", "StarterPlayerScripts", "",
               script("LocalScript", "CrashYardClient", "CrashYardClient.client.lua")))
x += "</roblox>\n"
out = os.path.join(ROOT, "CrashYard.rbxlx")
with open(out, "w", encoding="utf-8") as f:
    f.write(x)
xml.dom.minidom.parse(out)
print("wrote", out)
