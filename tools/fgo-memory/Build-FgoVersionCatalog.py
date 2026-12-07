"""Build version-pinned name catalogs from an installed APK (no game input).

Class layouts are inherited candidates, never proof of compatibility. Readers
must continue checking live class sizes, field offsets, and metadata anchors.
"""
import argparse
import collections
import gzip
import hashlib
import json
import struct
import zipfile
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("source_version", type=int)
    parser.add_argument("version_code", type=int)
    parser.add_argument("version_name")
    parser.add_argument("--library", type=Path, default=Path(__file__).resolve().parent)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.source_version == args.version_code:
        raise ValueError("Source and destination versions must differ")
    runtime = json.loads((args.library / ("runtime-schema-%s.json" % args.source_version)).read_text(encoding="utf-8-sig"))
    support = json.loads((args.library / ("support-schema-%s.json" % args.source_version)).read_text(encoding="utf-8-sig"))
    if runtime["versionCode"] != args.source_version or support["versionCode"] != args.source_version:
        raise ValueError("Source schema version mismatch")
    with zipfile.ZipFile(args.apk) as apk:
        metadata = apk.read("assets/bin/Data/Managed/Metadata/global-metadata.dat")
    magic, metadata_version = struct.unpack_from("<II", metadata)
    if magic != 0xFAB11BAF or metadata_version != 31:
        raise ValueError("Unexpected IL2CPP metadata header")
    offset, length = struct.unpack_from("<II", metadata, 24)
    if offset < 256 or length < 1 or offset + length > len(metadata):
        raise ValueError("Invalid IL2CPP name table bounds")
    names = metadata[offset:offset + length]
    positions = collections.defaultdict(list)
    cursor = 0
    for raw in names.split(b"\0")[:-1]:
        positions[raw.decode("utf-8", errors="replace")].append(offset + cursor)
        cursor += len(raw) + 1
    if cursor != length:
        raise ValueError("Unterminated IL2CPP name table")

    def unique(value, previous_offset=None):
        matches = positions[value]
        # Empty namespace names have no identity; retain the exact relative
        # position only when that byte is still an empty string in the new APK.
        if value == "" and previous_offset is not None:
            expected = offset + previous_offset - runtime["nameTable"]["fileOffset"]
            matches = [expected] if expected in matches else []
        if len(matches) != 1:
            raise ValueError("Missing or ambiguous metadata name: %r (%s)" % (value, len(matches)))
        return matches[0]

    types = [{"Name": t["Name"], "NameOffset": unique(t["Name"]), "InstanceSize": t["InstanceSize"]}
             for t in runtime["metadataTypes"]]
    by_name = {t["Name"]: t for t in types}
    support_names = [{"offset": unique(t["value"], t["offset"]), "value": t["value"]}
                     for t in support["metadataNames"]]
    support["metadataTypes"] = [by_name[t["Name"]] for t in support["metadataTypes"]]
    support["metadataNames"] = support_names
    runtime["metadataTypes"] = types
    runtime["nameTable"] = {"file": "runtime-names-%s.bin.gz" % args.version_code,
                            "sha256": hashlib.sha256(names).hexdigest().upper(),
                            "fileOffset": offset, "length": length}
    provenance = "Installed build %s APK names; build %s layouts require live verification" % (args.version_code, args.source_version)
    for schema in (runtime, support):
        schema.update(versionCode=args.version_code, versionName=args.version_name,
                      metadataSha256=hashlib.sha256(metadata).hexdigest().upper(), source=provenance)
    args.output.mkdir(parents=True, exist_ok=True)
    # mtime=0 keeps regenerated catalogs byte-for-byte reproducible.
    with (args.output / runtime["nameTable"]["file"]).open("wb") as raw:
        with gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0) as compressed:
            compressed.write(names)
    for prefix, schema in (("runtime", runtime), ("support", support)):
        path = args.output / ("%s-schema-%s.json" % (prefix, args.version_code))
        path.write_text(json.dumps(schema, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(path)


if __name__ == "__main__":
    main()
