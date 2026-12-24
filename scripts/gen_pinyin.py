"""Build the initial-letter index from a local pinyin-data checkout."""

import argparse
import hashlib
import json
from pathlib import Path
import unicodedata

SCRIPTS = Path(__file__).resolve().parent
DATA = SCRIPTS.parent / "data"
POLYPHONES = SCRIPTS / "polyphones.txt"
SOURCE = "https://github.com/mozillazg/pinyin-data"
REV = "5294a278fbb187bd8fe966b7e83151e0416f22b3"
HASHES = {
    "kMandarin_8105.txt": "3538219db8ef4809e8de51c82655aedabacbc54f92acbe6a0e6925156f845f76",
    "pinyin.txt": "5242bb4fb1efe352a9eeda8276c00cb6a503560f2c4a579382e9e2691e9846dc",
    "LICENSE": "9c048697be2502a16e8bcb282d5d465a07295b2def0ffb05a269c5d39dbe1586",
}


def records(text):
    for line in text.splitlines():
        if line.startswith("U+"):
            code, pinyin = line.partition("#")[0].split(":")
            yield chr(int(code[2:], 16)), pinyin.strip().split(",")


def initial(reading):
    letter = unicodedata.normalize("NFD", reading.strip().lower())[:1]
    if not "a" <= letter <= "z":
        raise SystemExit(f"Invalid reading: {reading!r}")
    return letter


def build_index(inputs, additions):
    result = {}
    for char, readings in records(inputs["kMandarin_8105.txt"]):
        if len(readings) != 1 or char in result:
            raise SystemExit(f"Expected one primary reading for {char}")
        result[char] = initial(readings[0])
    if len(result) != 8105:
        raise SystemExit(f"Expected 8105 code points, got {len(result)}")

    known = dict(records(inputs["pinyin.txt"]))
    for number, line in enumerate(additions.splitlines(), 1):
        fields = line.partition("#")[0].split()
        if not fields:
            continue
        where = f"{POLYPHONES.name}:{number}"
        if len(fields) != 3:
            raise SystemExit(f"{where}: expected character, reading and example")
        char, reading, example = fields
        if char not in result or char not in example or reading not in known.get(char, []):
            raise SystemExit(f"{where}: invalid character, reading or example: {line}")
        letter = initial(reading)
        if letter in result[char]:
            raise SystemExit(f"{where}: duplicate initial {letter} for {char}")
        result[char] = "".join(sorted(result[char] + letter))
    return result


def generate(source):
    inputs = {}
    notice = [f"Derived from {SOURCE}/tree/{REV}", "", "SHA-256"]
    for name, expected in HASHES.items():
        raw = (source / name).read_bytes()
        if hashlib.sha256(raw).hexdigest() != expected:
            raise SystemExit(f"{name}: unexpected checksum, use {REV}")
        notice.append(f"{expected}  {name}")
        inputs[name] = raw.decode("utf-8")

    additions = POLYPHONES.read_bytes()
    notice.append(f"{hashlib.sha256(additions).hexdigest()}  scripts/polyphones.txt (local)")
    result = build_index(inputs, additions.decode("utf-8"))
    return {
        "pinyin.json": json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2) + "\n",
        "NOTICE": "\n".join(notice) + "\n\n" + inputs["LICENSE"],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help=f"{SOURCE} at {REV}")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for name, text in generate(args.source).items():
        path = DATA / name
        if args.check:
            if not path.exists() or path.read_bytes() != text.encode():
                raise SystemExit(f"Out of date: {path}")
        else:
            DATA.mkdir(exist_ok=True)
            path.write_bytes(text.encode())


if __name__ == "__main__":
    main()
