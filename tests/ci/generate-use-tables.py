"""Generate Vision's Haxe USE data from HarfBuzz 14.0.0 and Unicode 17.

Pass the HarfBuzz release's src directory, UnicodeData.txt, and the output
UseData.hx path. Pass DerivedNormalizationProps.txt with --normalization
to regenerate the adjacent normalization module.
"""

import argparse
from base64 import b64encode
from itertools import groupby
from pathlib import Path
import re
from textwrap import wrap


def array(source, name, symbols=None):
    """Read one generated C numeric array with optional category names."""
    body = re.search(r"\b" + name + r"\[\d*\]\s*=\s*\{(.*?)\};", source, re.S)[1]
    return [
        int(token.rstrip("uU"), 0) if token[0].isdigit() else symbols[token]
        for token in re.findall(r"\b(?:0x[\da-fA-F]+|\d+[uU]?|[A-Za-z][A-Za-z0-9]*)\b", body)
    ]


def category_ranges(machine, table):
    """Expand the release's packed Unicode category trie into inclusive ranges."""
    categories = {
        name: int(value)
        for name, value in re.findall(r"#define use_syllable_machine_ex_(\w+) (\d+)u?", machine)
    }
    assert "packtab: [2^4,2^5,2^3,2^3,2^1]" in table
    narrow = array(table, "hb_use_u8", categories)
    wide = array(table, "hb_use_u16", categories)

    def lookup(code):
        page = code >> 7
        block = page >> 5
        low = (narrow[block >> 1] >> ((block & 1) * 4)) & 15
        middle = narrow[113 + low * 32 + (page & 31)]
        high = wide[middle * 8 + ((code >> 4) & 7)]
        return narrow[2953 + 2 * narrow[625 + high + ((code >> 1) & 7)] + (code & 1)]

    start = 0
    for category, group in groupby(map(lookup, range(921600))):
        end = start + sum(1 for _ in group)
        if category != 0:
            yield start, end - 1, category
        start = end


def scanner_data(machine):
    """Flatten the scanner's transition indirection and retain compact state/action pairs."""
    prefix = "_use_syllable_machine_"
    tables = {name: array(machine, prefix + name) for name in (
        "trans_keys", "key_spans", "index_offsets", "indicies", "trans_targs",
        "trans_actions", "from_state_actions", "eof_trans",
    )}
    count = len(tables["key_spans"])
    alphabet = max(int(value) for value in re.findall(r"#define use_syllable_machine_ex_\w+ (\d+)", machine)) + 1

    def transition(state, category):
        if category == alphabet:
            return tables["eof_trans"][state] - 1
        first, last = tables["trans_keys"][2 * state:2 * state + 2]
        span = tables["key_spans"][state]
        offset = category - first if span > 0 and first <= category <= last else span
        return tables["indicies"][tables["index_offsets"][state] + offset]

    data = bytearray()
    for state in range(count):
        data.append(int(bool(tables["from_state_actions"][state])))
        for category in range(alphabet + 1):
            index = transition(state, category)
            data.extend((255, 0) if index < 0 else (tables["trans_targs"][index], tables["trans_actions"][index]))
    start = int(re.search(r"use_syllable_machine_start\s*=\s*(\d+)", machine)[1])
    return alphabet, start, data


def mark_ranges(unicode_data):
    """Read the Unicode General_Category Mark groups used for the ZWNJ rule."""
    starts = []
    pending = None
    for line in unicode_data.splitlines():
        row = line.split(";")
        if not row[2].startswith("M"):
            continue
        code = int(row[0], 16)
        if row[1].endswith(", First>"):
            pending = code
            continue
        first = pending if row[1].endswith(", Last>") else code
        pending = None
        if starts and starts[-1][1] + 1 == first:
            starts[-1] = starts[-1][0], code
        else:
            starts.append((first, code))
    return starts


def invalid_sequences(source):
    """Read sorted invalid clusters, giving shorter matching prefixes precedence."""
    rows = set()
    for line in source.splitlines():
        rule = line.partition("#")[0].partition(";")[0]
        values = [int(token, 16) for token in rule.split()]
        if values:
            assert len(values) in (2, 3)
            rows.add(tuple(values + [0] * (3 - len(values))))
    return sorted(rows)


def emit_ranges(name, ranges):
    """Format readable, fixed-width range tuples as Haxe source."""
    rows = [",".join(f"0x{int(value):x}" for value in group) for group in ranges]
    return f"\tpublic static final {name}:Array<Int> = [\n" + "\n".join(
        "\t\t" + ", ".join(rows[start:start + 6]) + "," for start in range(0, len(rows), 6)
    ) + "\n\t];\n"


def emit_records(name, records):
    """Emit little-endian 24-bit Unicode records without a large JVM initializer."""
    packed = b"".join(value.to_bytes(3, "little") for record in records for value in record)
    encoded = ' +\n\t\t'.join('"' + line + '"' for line in wrap(b64encode(packed).decode(), 100))
    return f"\tpublic static final {name}:Bytes = Base64.decode(\n\t\t{encoded});\n"


def normalization_tables(unicode_data, derived_properties):
    """Build canonical decomposition, composition, and combining-class tables."""
    excluded = set()
    for line in derived_properties.splitlines():
        fields = [value.strip() for value in line.partition("#")[0].split(";")]
        if len(fields) < 2 or fields[1] != "Full_Composition_Exclusion":
            continue
        first, _, last = fields[0].partition("..")
        excluded.update(range(int(first, 16), int(last or first, 16) + 1))

    combining = []
    decompositions = []
    compositions = []
    for line in unicode_data.splitlines():
        fields = line.split(";")
        code = int(fields[0], 16)
        combining_class = int(fields[3])
        if combining_class != 0:
            if combining and combining[-1][1] + 1 == code and combining[-1][2] == combining_class:
                combining[-1] = combining[-1][0], code, combining_class
            else:
                combining.append((code, code, combining_class))
        parts = fields[5].split()
        if not parts or parts[0].startswith("<"):
            continue
        assert len(parts) <= 2
        first = int(parts[0], 16)
        second = int(parts[1], 16) if len(parts) == 2 else 0
        decompositions.append((code, first, second))
        if second and code not in excluded:
            compositions.append((first, second, code))
    compositions.sort()
    return combining, decompositions, compositions


def main():
    """Write the versioned USE data module to the requested output path."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("harfbuzz_src", type=Path)
    parser.add_argument("unicode_data", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--normalization", type=Path, help="Unicode DerivedNormalizationProps.txt")
    args = parser.parse_args()
    machine = (args.harfbuzz_src / "hb-ot-shaper-use-machine.hh").read_text()
    table = (args.harfbuzz_src / "hb-ot-shaper-use-table.hh").read_text()
    invalid_clusters = (args.harfbuzz_src / "ms-use" / "IndicShapingInvalidCluster.txt").read_text()
    alphabet, start, scanner = scanner_data(machine)
    encoded = ' +\n\t\t'.join('"' + line + '"' for line in wrap(b64encode(scanner).decode(), 100))
    unicode_data = args.unicode_data.read_text()
    args.output.write_text(
        "package vision.formats._internal.fonts.unicode;\n\n"
        "import haxe.crypto.Base64;\nimport haxe.io.Bytes;\n\n"
        "// Generated by tests/ci/generate-use-tables.py from HarfBuzz 14.0.0.\n"
        "// HarfBuzz and Unicode notices are in HARFBUZZ-LICENSE and LICENSE.\n\n"
        "/** Character ranges and state transitions for Unicode 17 Universal Shaping. **/\n"
        "@:noCompletion\nclass UseData {\n"
        f"\tpublic static inline var ALPHABET = {alphabet};\n"
        f"\tpublic static inline var START = {start};\n"
        "\t/** Per state, a start flag followed by state/action pairs, including end of input. **/\n"
        f"\tpublic static final scanner:Bytes = Base64.decode(\n\t\t{encoded});\n\n"
        + emit_ranges("categories", category_ranges(machine, table))
        + "\n" + emit_ranges("marks", mark_ranges(unicode_data))
        + "\n" + emit_ranges("invalidSequences", invalid_sequences(invalid_clusters)) + "}\n"
    )

    if args.normalization is not None:
        combining, decompositions, compositions = normalization_tables(unicode_data, args.normalization.read_text())
        args.output.with_name("NormalizationData.hx").write_text(
            "package vision.formats._internal.fonts.unicode;\n\n"
            "import haxe.crypto.Base64;\nimport haxe.io.Bytes;\n\n"
            "// Generated by tests/ci/generate-use-tables.py from Unicode 17.0.0. See LICENSE.\n\n"
            "/** Canonical decomposition, composition, and combining-class data. **/\n"
            "@:noCompletion\nclass NormalizationData {\n"
            + emit_records("combining", combining)
            + "\n" + emit_records("decompositions", decompositions)
            + "\n" + emit_records("compositions", compositions)
            + "}\n"
        )


if __name__ == "__main__":
    main()
