#!/usr/bin/env python3
"""Validate a plugin.json manifest against the vendored Dux Shell schema.

Usage: plugin-manifest-check.py <schema.json> <plugin.json> [--id-pattern REGEX]

The schema in tests/fixtures/ is a byte-identical copy of upstream
quickshell/PLUGINS/plugin-schema.json; re-copy it (and rename it to the new
version) when the shell release notes the manifest changed.

--id-pattern exists as a generic override hatch; the plugin currently needs
no override: the published id ("pasteSnippets") follows the schema's camelCase
pattern since the 2026-12-20 rename (was "paste-snippets", validated then via
this flag's hyphen pattern). The id is baked into consumer config
(plugins."pasteSnippets"), the plugin settings key and the state file name.
Everything else is validated verbatim, so a missing/renamed/ill-typed field
still fails the build.
"""

import argparse
import copy
import json
import sys

from jsonschema import Draft7Validator


def fail(path, message):
    print(f":: {path}: {message}", file=sys.stderr)


def main(argv):
    parser = argparse.ArgumentParser()
    parser.add_argument("schema")
    parser.add_argument("manifest")
    parser.add_argument("--id-pattern", dest="id_pattern", default=None)
    args = parser.parse_args(argv)

    with open(args.schema, encoding="utf-8") as handle:
        schema = json.load(handle)
    with open(args.manifest, encoding="utf-8") as handle:
        manifest = json.load(handle)

    if args.id_pattern:
        schema = copy.deepcopy(schema)
        schema["properties"]["id"]["pattern"] = args.id_pattern

    Draft7Validator.check_schema(schema)

    errors = sorted(
        Draft7Validator(schema).iter_errors(manifest),
        key=lambda error: [str(part) for part in error.absolute_path],
    )
    if errors:
        for error in errors:
            location = "/".join(str(part) for part in error.absolute_path) or "<root>"
            fail(location, error.message)
        print(
            f"plugin-manifest-check: {len(errors)} violation(s) in {args.manifest}",
            file=sys.stderr,
        )
        return 1

    print(f"plugin-manifest-check: {args.manifest} is valid against {args.schema}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
