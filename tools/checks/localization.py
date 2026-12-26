#!/usr/bin/env python3
"""check that every Yoko localization has the same keys as English"""

import argparse
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
LANGUAGES = ("en", "ru", "ja", "zh-Hans")
STRINGS = ("Localizable.strings", "InfoPlist.strings")


class StringsError(RuntimeError):
    pass


def decode(path):
    data = path.read_bytes()
    if data.startswith(b"\xff\xfe") or data.startswith(b"\xfe\xff"):
        return data.decode("utf-16")
    return data.decode("utf-8-sig")


class Reader:
    def __init__(self, text, path):
        self.text = text
        self.path = path
        self.index = 0
        self.line = 1

    def error(self, message):
        raise StringsError("%s:%d: %s" % (self.path, self.line, message))

    def skip(self):
        text = self.text
        while True:
            if self.index >= len(text):
                return
            char = text[self.index]
            if char == "\n":
                self.line += 1
                self.index += 1
            elif char in " \t\r":
                self.index += 1
            elif text.startswith("//", self.index):
                end = text.find("\n", self.index)
                if end < 0:
                    self.index = len(text)
                    return
                self.index = end
            elif text.startswith("/*", self.index):
                end = text.find("*/", self.index + 2)
                if end < 0:
                    self.error("unterminated block comment")
                self.line += text.count("\n", self.index, end)
                self.index = end + 2
            else:
                return

    def quoted(self):
        text = self.text
        self.index += 1
        value = []
        while self.index < len(text):
            char = text[self.index]
            if char == '"':
                self.index += 1
                return "".join(value)
            if char == "\\":
                self.index += 1
                if self.index >= len(text):
                    self.error("unterminated escape")
                escaped = text[self.index]
                mapping = {
                    "n": "\n",
                    "t": "\t",
                    "r": "\r",
                    '"': '"',
                    "\\": "\\",
                    "'": "'",
                }
                if escaped in mapping:
                    value.append(mapping[escaped])
                    self.index += 1
                elif escaped in ("U", "u"):
                    start = self.index + 1
                    digits = text[start : start + 4]
                    if len(digits) != 4:
                        self.error("short unicode escape")
                    try:
                        value.append(chr(int(digits, 16)))
                    except ValueError:
                        self.error("bad unicode escape")
                    self.index = start + 4
                else:
                    value.append(escaped)
                    self.index += 1
                continue
            if char == "\n":
                self.line += 1
            value.append(char)
            self.index += 1
        self.error("unterminated string")

    def token(self):
        self.skip()
        if self.index >= len(self.text):
            self.error("unexpected end of file")
        if self.text[self.index] == '"':
            return self.quoted()
        start = self.index
        while self.index < len(self.text):
            char = self.text[self.index]
            if char in ' \t\r\n=;':
                break
            self.index += 1
        if self.index == start:
            self.error("expected a key or value")
        return self.text[start : self.index]

    def entries(self):
        keys = {}
        while True:
            self.skip()
            if self.index >= len(self.text):
                return keys
            key = self.token()
            self.skip()
            if self.index < len(self.text) and self.text[self.index] == "=":
                self.index += 1
                self.skip()
                self.token()
                self.skip()
            if self.index >= len(self.text) or self.text[self.index] != ";":
                self.error("expected ; after %r" % key)
            self.index += 1
            if key in keys:
                self.error("duplicate key %r" % key)
            keys[key] = self.line


def load(path):
    if not path.is_file():
        raise StringsError("%s is missing" % path)
    return Reader(decode(path), path).entries()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root", help="project root; default is the directory above tools"
    )
    args = parser.parse_args()
    root = Path(args.root).resolve() if args.root else ROOT

    failed = False
    for name in STRINGS:
        tables = {}
        for language in LANGUAGES:
            path = root / "app" / "l10n" / ("%s.lproj" % language) / name
            tables[language] = load(path)
        english = tables["en"]
        if not english:
            raise StringsError("en %s has no keys" % name)
        if name == "Localizable.strings":
            shell = root / "engine" / "yoko_ios" / "shell"
            for source in sorted(shell.glob("*.mm")):
                keys = re.findall(r'(?:YKText\(@"|Localized\(")([^"]+)"', source.read_text())
                for key in sorted(set(keys) - set(english)):
                    print("%s: missing translation for %r" % (source.name, key), file=sys.stderr)
                    failed = True
        for language in LANGUAGES[1:]:
            current = tables[language]
            missing = sorted(set(english) - set(current))
            extra = sorted(set(current) - set(english))
            if missing or extra:
                failed = True
                if missing:
                    print(
                        "%s %s is missing %d keys: %s"
                        % (language, name, len(missing), ", ".join(missing)),
                        file=sys.stderr,
                    )
                if extra:
                    print(
                        "%s %s has %d extra keys: %s"
                        % (language, name, len(extra), ", ".join(extra)),
                        file=sys.stderr,
                    )
        print("%s: %d keys, %d languages" % (name, len(english), len(LANGUAGES)))
    if failed:
        raise SystemExit(1)


if __name__ == "__main__":
    try:
        main()
    except StringsError as error:
        raise SystemExit("yoko: %s" % error) from error
