#!/usr/bin/env python3
"""Rojo суулгаагүй үед src/ хавтаснаас GobiCaravan.rbxlx place файл үүсгэнэ.

Ажиллуулах:  python3 tools/build_place.py
Rojo-той бол оронд нь:  rojo build -o GobiCaravan.rbxlx
"""
import os
import sys
from xml.sax.saxutils import escape

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src")
ref_counter = [0]


def ref():
    ref_counter[0] += 1
    return "RBX%08X" % ref_counter[0]


def item(cls, name, children="", source=None, extra=""):
    props = '<string name="Name">%s</string>' % escape(name) + extra
    if source is not None:
        if "]]>" in source:
            sys.exit("']]>' кодод байна: " + name)
        props += '<ProtectedString name="Source"><![CDATA[%s]]></ProtectedString>' % source
    return '<Item class="%s" referent="%s"><Properties>%s</Properties>%s</Item>' % (cls, ref(), props, children)


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def module_children(folder, skip):
    out = ""
    for fname in sorted(os.listdir(folder)):
        if fname == skip or not fname.endswith(".luau"):
            continue
        name = fname[: -len(".luau")]
        out += item("ModuleScript", name, source=read(os.path.join(folder, fname)))
    return out


def script_with_modules(folder, init_name, cls, name):
    src = read(os.path.join(folder, init_name))
    return item(cls, name, children=module_children(folder, init_name), source=src)


def main():
    shared = item("Folder", "Shared", children=module_children(os.path.join(SRC, "shared"), None))
    server = script_with_modules(os.path.join(SRC, "server"), "init.server.luau", "Script", "Server")
    client = script_with_modules(os.path.join(SRC, "client"), "init.client.luau", "LocalScript", "Client")

    body = ""
    body += item("Workspace", "Workspace")
    # Future lighting: real shadows from lanterns, candles and lamps indoors
    body += item("Lighting", "Lighting", extra='<token name="Technology">4</token>')
    body += item("ReplicatedStorage", "ReplicatedStorage", children=shared)
    body += item("ServerScriptService", "ServerScriptService", children=server)
    body += item("StarterPlayer", "StarterPlayer", children=item("StarterPlayerScripts", "StarterPlayerScripts", children=client))

    xml = (
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
        + body
        + "</roblox>"
    )
    out = os.path.join(ROOT, "GobiCaravan.rbxlx")
    with open(out, "w", encoding="utf-8") as f:
        f.write(xml)
    print("Бэлэн: " + out)


if __name__ == "__main__":
    main()
