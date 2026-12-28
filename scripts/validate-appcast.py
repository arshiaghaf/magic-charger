"""Check the exact advertised downloader contract before publishing an update."""
import base64
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

def validate(feed, archive, version, build):
    ns = {"s": "http://www.andymatuschak.org/xml-namespaces/sparkle"}
    channel = ET.parse(feed).find("./channel")
    if channel is None or [el.text for el in channel.findall("s:bundleIdentifier", ns)] != ["co.arshia.magiccharger"]:
        raise ValueError("Unexpected feed bundle identity")
    items = channel.findall("item")
    if len(items) != 1:
        raise ValueError("Expected one full update")
    item = items[0]
    enc = item.find("enclosure")
    expected = f"https://github.com/arshiaghaf/magic-charger/releases/download/v{version}/Magic-Charger-{version}.dmg"
    if (enc is None or enc.get("url") != expected or
        enc.get("length") != str(archive.stat().st_size) or
        item.findtext("s:version", namespaces=ns) != build or
        item.findtext("s:shortVersionString", namespaces=ns) != version or
        item.findtext("s:hardwareRequirements", namespaces=ns) != "arm64" or
        item.findtext("s:minimumSystemVersion", namespaces=ns) not in ("14.0", "14.0.0")):
        raise ValueError("Unexpected update version, build, deployment target, URL or length")
    signature = enc.get("{%s}edSignature" % ns["s"], "")
    if len(base64.b64decode(signature, validate=True)) != 64:
        raise ValueError("Missing or malformed Sparkle enclosure signature")
    return signature

if __name__ == "__main__":
    print(validate(Path(sys.argv[1]), Path(sys.argv[2]), *sys.argv[3:]))
