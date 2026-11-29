"""Release zip check for BullyTGD.

The zip must open with one folder named after the TOC, hold the TOC, every file it lists and the
icon its ## IconTexture names (when that icon is the addon's own) inside that folder, and leave out
the development folders.

Usage: python -P check_release_zip.py <zip> <toc>
"""
import sys
import zipfile
from pathlib import Path

DEV_FOLDERS = (".github/", "tests/", "tools/")


def toc_lines(toc):
    return [line.strip() for line in toc.read_text(encoding="utf-8-sig").splitlines()]


def toc_files(toc):
    return [line.replace("\\", "/") for line in toc_lines(toc) if line and not line.startswith("#")]


def toc_field(toc, wanted):
    for line in toc_lines(toc):
        if line.startswith("##"):
            key, _, value = line[2:].partition(":")
            if key.strip() == wanted:
                return value.strip()
    return ""


def own_icon(toc):
    prefix = f"interface/addons/{toc.stem.lower()}/"
    icon = toc_field(toc, "IconTexture").replace("\\", "/")
    return [icon[len(prefix):]] if icon.lower().startswith(prefix) else []


def zip_problems(names, toc):
    folder = toc.stem + "/"
    problems = []
    if not names or names[0] != folder:
        problems.append(f"the first entry is {names[0] if names else 'nothing'}, not {folder}")
    problems += [f"{name} is outside {folder}" for name in names if not name.startswith(folder)]
    problems += [f"{name} is a development file" for name in names if name[len(folder):].startswith(DEV_FOLDERS)]
    problems += [f"{folder}{rel} is missing" for rel in [toc.name] + toc_files(toc) + own_icon(toc) if folder + rel not in names]
    return problems


def main():
    archive, toc = Path(sys.argv[1]), Path(sys.argv[2])
    with zipfile.ZipFile(archive) as release:
        names = release.namelist()
    problems = zip_problems(names, toc)
    for problem in problems:
        print("ZIP", problem)
    print(f"zip: {len(names)} entries checked")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
