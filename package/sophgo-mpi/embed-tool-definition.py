#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Pack the tuning tool's definition file the way the vendor script does.

The vendor's generate_toolJson.sh zips pqtool_definition.json and turns the
archive into a C array with "xxd -i". This does the same two steps without
needing zip and xxd on the build host, and with a fixed timestamp so that
the result is reproducible.

usage: embed-tool-definition.py pqtool_definition.json cvi_pqtool_json.h
"""
import io
import sys
import zipfile

src, dst = sys.argv[1], sys.argv[2]
buf = io.BytesIO()
with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
    info = zipfile.ZipInfo("pqtool_definition.json", date_time=(1980, 1, 1, 0, 0, 0))
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = 0o644 << 16
    with open(src, "rb") as f:
        z.writestr(info, f.read())
data = buf.getvalue()

with open(dst, "w") as out:
    out.write("unsigned char pqtool_definition_json[] = {\n")
    for i in range(0, len(data), 12):
        out.write("  " + ", ".join("0x%02x" % b for b in data[i:i + 12]) + ",\n")
    out.write("};\nunsigned int pqtool_definition_json_len = %d;\n" % len(data))
