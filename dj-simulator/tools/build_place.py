"""Build DJSimulator.rbxlx: a Roblox place file with the scripts wired in.

Usage: python3 tools/build_place.py   (run from dj-simulator/)
Open the output in Roblox Studio and press Play. Same layout as default.project.json.
"""
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
_ref = 0


def ref():
    global _ref
    _ref += 1
    return f"RBX{_ref:08X}"


def cdata(src):
    return "<![CDATA[" + src.replace("]]>", "]]]]><![CDATA[>") + "]]>"


def item(cls, name, props="", children=""):
    return (f'<Item class="{cls}" referent="{ref()}"><Properties>'
            f'<string name="Name">{escape(name)}</string>{props}</Properties>{children}</Item>')


def script(cls, name, path):
    src = (ROOT / path).read_text(encoding="utf-8")
    return item(cls, name, f'<ProtectedString name="Source">{cdata(src)}</ProtectedString>')


def color(r, g, b):
    return f'<Color3uint8 name="Color3uint8">{0xFF000000 | r << 16 | g << 8 | b}</Color3uint8>'


def part(cls, name, size, pos, rgb, material=256):
    x, y, z = pos
    sx, sy, sz = size
    return item(cls, name,
                '<bool name="Anchored">true</bool>'
                f'<Vector3 name="size"><X>{sx}</X><Y>{sy}</Y><Z>{sz}</Z></Vector3>'
                f'<CoordinateFrame name="CFrame"><X>{x}</X><Y>{y}</Y><Z>{z}</Z>'
                '<R00>1</R00><R01>0</R01><R02>0</R02><R10>0</R10><R11>1</R11><R12>0</R12>'
                '<R20>0</R20><R21>0</R21><R22>1</R22></CoordinateFrame>'
                + color(*rgb) + f'<token name="Material">{material}</token>')


workspace = item("Workspace", "Workspace", '<bool name="StreamingEnabled">false</bool>', children=(
    part("Part", "Baseplate", (512, 20, 512), (0, -10, 0), (25, 22, 45))
    + part("SpawnLocation", "SpawnLocation", (6, 1, 6), (0, 0.5, 40), (0, 229, 255), material=288)
))
lighting = item("Lighting", "Lighting", '<float name="ClockTime">0</float>')
def folder_children(rel):
    """Map a source folder like Rojo: *.server.lua -> Script, *.client.lua -> LocalScript, *.lua -> ModuleScript."""
    out = ""
    for f in sorted((ROOT / rel).iterdir()):
        if f.is_dir():
            out += item("Folder", f.name, children=folder_children(f"{rel}/{f.name}"))
        elif f.name.endswith(".server.lua"):
            out += script("Script", f.name[:-len(".server.lua")], f"{rel}/{f.name}")
        elif f.name.endswith(".client.lua"):
            out += script("LocalScript", f.name[:-len(".client.lua")], f"{rel}/{f.name}")
        elif f.name.endswith(".lua"):
            out += script("ModuleScript", f.name[:-len(".lua")], f"{rel}/{f.name}")
    return out


replicated = item("ReplicatedStorage", "ReplicatedStorage",
                  children=item("Folder", "Shared", children=folder_children("src/shared")))
server = item("ServerScriptService", "ServerScriptService", children=folder_children("src/server"))
starter = item("StarterPlayer", "StarterPlayer", children=item(
    "StarterPlayerScripts", "StarterPlayerScripts", children=folder_children("src/client")))

doc = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
       'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
       'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
       + workspace + lighting + replicated + server + starter + "</roblox>")

out = ROOT / "DJSimulator.rbxlx"
out.write_text(doc, encoding="utf-8")
print(f"wrote {out}")
