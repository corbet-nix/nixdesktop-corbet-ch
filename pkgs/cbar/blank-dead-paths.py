# SPDX-License-Identifier: MIT OR Apache-2.0
# Blank the dead store paths an ELF file keeps after patchelf has replaced its loader and library path.
# usage: blank-dead-paths.py FILE OLD_RUNPATH OLD_INTERPRETER NEW_RUNPATH NEW_INTERPRETER
# patchelf writes a new string and leaves the old one in the file, unused. The old strings are overwritten with zero bytes, and the
# file must then hold no store path except those of its new library path and loader (and none that the old ones named alone).
import re
import sys

path, old_runpath, old_interpreter, new_runpath, new_interpreter = sys.argv[1:]
with open(path, "rb") as f:
    data = f.read()
for old, new in ((old_runpath, new_runpath), (old_interpreter, new_interpreter)):
    if old and old != new:
        data = data.replace(old.encode(), b"\0" * len(old.encode()))
store_path = re.compile(rb"/nix/store/[0-9a-z]{32}-[^\0:/]+")
used = {m.group(0) for m in store_path.finditer((new_runpath + ":" + new_interpreter).encode())}
left = {m.group(0) for m in store_path.finditer(data)} - used
if left:
    sys.exit(f"{path}: store paths left in the file that it does not use: {sorted(p.decode() for p in left)}")
with open(path, "wb") as f:
    f.write(data)
