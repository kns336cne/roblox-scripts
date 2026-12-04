"""Convert a client-geometry-v1 JSON export into a static .rbxlx reconstruction.

Usage: python3 geometry_to_rbxlx.py MAP_ARMES_3D.json [output.rbxlx]
Only Python's standard library is needed. No code from the dump is executed.
"""
import json
import sys
from pathlib import Path
from xml.etree import ElementTree as ET


def convert(data):
    if data.get("format") != "client-geometry-v1":
        raise ValueError("Expected a client-geometry-v1 geometry export")
    document = ET.Element("roblox", version="4")
    serial = 0

    def item(parent, classname, name):
        nonlocal serial
        serial += 1
        node = ET.SubElement(parent, "Item", {"class": classname, "referent": f"RBX{serial}"})
        props = ET.SubElement(node, "Properties")
        ET.SubElement(props, "string", name="Name").text = str(name)
        return node, props

    def scalar(props, kind, name, value):
        if value is not None:
            ET.SubElement(props, kind, name=name).text = str(value).lower() if isinstance(value, bool) else str(value)

    def triple(props, kind, name, values, fields=("X", "Y", "Z")):
        node = ET.SubElement(props, kind, name=name)
        for key, value in zip(fields, values):
            ET.SubElement(node, key).text = str(float(value))

    def content(props, name, value):
        node = ET.SubElement(props, "Content", name=name)
        ET.SubElement(node, "url" if value else "null").text = value or None

    workspace, _ = item(document, "Workspace", "Workspace")
    map_model, _ = item(workspace, "Model", "RecoveredMap")
    weapons_model, _ = item(workspace, "Model", "RecoveredWeaponModels")
    visuals_model, _ = item(workspace, "Model", "RecoveredClientVisuals")
    counts = {"mapParts": 0, "weaponParts": 0, "visualParts": 0, "unionPlaceholders": 0, "skippedTerrain": 0}
    allowed = {"Part", "MeshPart", "WedgePart", "CornerWedgePart", "TrussPart", "Seat", "VehicleSeat", "SpawnLocation"}

    def part(parent, record, offset=None):
        classname = record.get("className", "Part")
        if classname not in allowed:
            counts["unionPlaceholders"] += 1
            classname = "Part"
        node, props = item(parent, classname, record.get("name", "Part"))
        triple(props, "Vector3", "size", record["size"])
        rgb = [max(0, min(255, round(float(c) * 255))) for c in record["color"]]
        scalar(props, "Color3uint8", "Color3uint8", (rgb[0] << 16) | (rgb[1] << 8) | rgb[2])
        cf = list(record["cframe"])
        if len(cf) != 12:
            raise ValueError("CFrame must have 12 components")
        if offset:
            cf[:3] = [cf[i] + offset[i] for i in range(3)]
        frame = ET.SubElement(props, "CoordinateFrame", name="CFrame")
        for key, value in zip(("X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"), cf):
            ET.SubElement(frame, key).text = str(float(value))
        # A static reconstruction prevents unconnected parts from falling apart.
        scalar(props, "bool", "Anchored", True)
        scalar(props, "bool", "CanCollide", record.get("canCollide", True))
        scalar(props, "bool", "CastShadow", record.get("castShadow", True))
        scalar(props, "float", "Transparency", record.get("transparency", 0))
        scalar(props, "float", "Reflectance", record.get("reflectance", 0))
        scalar(props, "token", "Material", record.get("material", 256))
        if classname == "Part":
            scalar(props, "token", "shape", record.get("shape", 1))
        if classname == "MeshPart":
            content(props, "MeshId", record.get("meshId"))
            content(props, "TextureID", record.get("textureId"))
            if record.get("meshSize"):
                triple(props, "Vector3", "InitialSize", record["meshSize"])
        for decoration in record.get("decorations", []):
            dc = decoration.get("className")
            if dc not in {"SpecialMesh", "BlockMesh", "CylinderMesh", "Decal", "Texture", "SurfaceAppearance"}:
                continue
            _, dp = item(node, dc, dc)
            if dc in {"SpecialMesh", "BlockMesh", "CylinderMesh"}:
                triple(dp, "Vector3", "Scale", decoration["scale"])
                triple(dp, "Vector3", "Offset", decoration["offset"])
                if dc == "SpecialMesh":
                    scalar(dp, "token", "MeshType", decoration["meshType"])
                    content(dp, "MeshId", decoration.get("meshId"))
                    content(dp, "TextureId", decoration.get("textureId"))
                    triple(dp, "Vector3", "VertexColor", decoration.get("vertexColor", [1, 1, 1]))
            elif dc in {"Decal", "Texture"}:
                content(dp, "Texture", decoration.get("texture"))
                scalar(dp, "token", "Face", decoration["face"])
                scalar(dp, "float", "Transparency", decoration.get("transparency", 0))
                triple(dp, "Color3", "Color3", decoration.get("color", [1, 1, 1]), ("R", "G", "B"))
                for key in ("StudsPerTileU", "StudsPerTileV", "OffsetStudsU", "OffsetStudsV"):
                    scalar(dp, "float", key, decoration.get(key[0].lower() + key[1:]))
            else:
                for key in ("ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap"):
                    content(dp, key, decoration.get(key[0].lower() + key[1:]))
                scalar(dp, "token", "AlphaMode", decoration.get("alphaMode", 0))

    for record in data.get("map", []):
        # Terrain inherits BasePart but its bounding box is not terrain geometry.
        if record.get("className") == "Terrain":
            counts["skippedTerrain"] += 1
            continue
        part(map_model, record)
        counts["mapParts"] += 1
    # Put static weapon copies in a gallery away from the captured map.
    for index, weapon in enumerate(data.get("weapons", [])):
        model, _ = item(weapons_model, "Model", weapon.get("name", "Weapon"))
        parts = weapon.get("parts", [])
        if not parts:
            continue
        base = parts[0]["cframe"][:3]
        offset = [(index % 12) * 15 - base[0], 5000 - base[1], (index // 12) * 15 - base[2]]
        for record in parts:
            part(model, record, offset)
            counts["weaponParts"] += 1
    for index, visual in enumerate(data.get("visualModels", [])):
        model, _ = item(visuals_model, "Model", visual.get("name", "Visual"))
        parts = visual.get("parts", [])
        if not parts:
            continue
        base = parts[0]["cframe"][:3]
        offset = [(index % 12) * 20 - base[0], 5020 - base[1], (index // 12) * 20 - base[2]]
        for record in parts:
            part(model, record, offset)
            counts["visualParts"] += 1
    return document, counts


if __name__ == "__main__":
    source = Path(sys.argv[1])
    destination = Path(sys.argv[2]) if len(sys.argv) > 2 else source.with_suffix(".rbxlx")
    if destination.exists():
        raise SystemExit(f"Output already exists: {destination}")
    tree, counts = convert(json.loads(source.read_text(encoding="utf-8")))
    ET.ElementTree(tree).write(destination, encoding="utf-8", xml_declaration=True)
    print(destination, counts)
