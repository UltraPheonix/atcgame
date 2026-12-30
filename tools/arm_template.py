#!/usr/bin/env python3
"""The official Mac template of Godot holds only a program for Intel and Apple chips together. This adds the Apple half of it to the template as
godot_macos_release.arm64, so that the preset "arm64" works and the app is about 90 MB smaller. Does nothing when it is already there.
   python3 -I tools/arm_template.py [macos.zip]"""
import glob, os, struct, sys, zipfile
ARM = 0x0100000C; IN = "macos_template.app/Contents/MacOS/godot_macos_release.universal"; OUT = IN.replace("universal", "arm64")
home = os.path.expanduser("~")
places = sys.argv[1:] or glob.glob(home + "/.local/share/godot/export_templates/4.7.2.stable/macos.zip") + glob.glob(home + "/Library/Application Support/Godot/export_templates/4.7.2.stable/macos.zip")
if not places: sys.exit("arm_template: no Mac template of Godot 4.7.2 found; install the export templates first")
for p in places:
    with zipfile.ZipFile(p) as z:
        if OUT in z.namelist(): print("the template has the Apple program already"); continue
        b = z.read(IN)
    magic, n = struct.unpack(">II", b[:8])
    if magic != 0xCAFEBABE: sys.exit("arm_template: %s is not what I expect" % IN)
    part = next((struct.unpack(">IIIII", b[8 + i * 20:28 + i * 20]) for i in range(n) if struct.unpack(">I", b[8 + i * 20:12 + i * 20])[0] == ARM), None)
    if part is None: sys.exit("arm_template: there is no Apple half in it")
    thin = b[part[2]:part[2] + part[3]]
    if struct.unpack("<II", thin[:8]) != (0xFEEDFACF, ARM) or len(thin) != part[3]: sys.exit("arm_template: the half I cut out is not a program for Apple chips")
    i = zipfile.ZipInfo(OUT, (2026, 1, 1, 0, 0, 0)); i.external_attr = 0o100755 << 16; i.create_system = 3; i.compress_type = zipfile.ZIP_DEFLATED
    with zipfile.ZipFile(p, "a") as z: z.writestr(i, thin)
    print("added the Apple program to the template: %d MB instead of %d MB" % (len(thin) // 10**6, len(b) // 10**6))
