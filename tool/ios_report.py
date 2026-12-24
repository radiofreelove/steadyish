"""Prints what an iOS test run found and keeps its pictures.

    python3 tool/ios_report.py RESULT.xcresult XCODEBUILD.log PICTURE_FOLDER

A build error is in the log. A test failure is in the result bundle. Both end up
here in plain text, with a small copy of every picture, so nobody has to download
anything to see what broke. To unpack the pictures from a GitHub log:

    gh run view --job JOB --log > run.log
    python3 tool/ios_report.py --pictures-from run.log PICTURE_FOLDER
"""

import base64
import json
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

TROUBLE = re.compile(r"\b(error|warning): |\*\* \w[\w ]* FAILED|Testing failed")

# GitHub puts the job, the step and the time in front of every line.
STAMP = re.compile(r"^.*?\d{4}-\d\d-\d\dT[\d:.]+Z ")
PICTURE = re.compile(r"##\[group\]Picture: ([\w .-]+\.jpg)$")


def xcresult(*arguments):
    """Runs xcresulttool and returns what it printed, or None."""
    run = subprocess.run(["xcrun", "xcresulttool", *arguments], capture_output=True, text=True)
    return run.stdout if run.returncode == 0 else None


def cases(node, path=()):
    """Yields every test case with the names above it."""
    here = (*path, node.get("name", ""))
    if node.get("nodeType") == "Test Case":
        yield here, node
    for child in node.get("children", []):
        yield from cases(child, here)


def messages(node):
    """Yields every failure message below a node."""
    for child in node.get("children", []):
        if child.get("nodeType") == "Failure Message":
            yield child["name"]
        yield from messages(child)


def show(picture):
    """Prints a small copy of a picture as text, folded away in GitHub's log."""
    with tempfile.TemporaryDirectory() as folder:
        small = pathlib.Path(folder, "small.jpg")
        size = ["-Z", "900", "-s", "format", "jpeg", "-s", "formatOptions", "40"]
        subprocess.run(["sips", *size, str(picture), "--out", str(small)], capture_output=True, check=True)
        text = base64.b64encode(small.read_bytes()).decode()
    print(f"::group::Picture: {picture.stem}.jpg")
    for start in range(0, len(text), 3000):
        print(text[start : start + 3000])
    print("::endgroup::")


def tell(note):
    """Prints a text attachment, folded away in GitHub's log."""
    print(f"::group::Text: {note.stem}")
    for line in note.read_text(errors="replace").splitlines()[:400]:
        print(f"  {line[:300]}")
    print("::endgroup::")


def unpack(log, pictures):
    """Writes the pictures that a GitHub log carries."""
    pictures.mkdir(parents=True, exist_ok=True)
    name, text = None, []
    for line in log.read_text(errors="replace").splitlines():
        line = STAMP.sub("", line)
        if start := PICTURE.search(line):
            name, text = start[1], []
        elif name and line == "##[endgroup]":
            (pictures / name).write_bytes(base64.b64decode("".join(text)))
            name = None
        elif name:
            text.append(line)


def unused(path):
    """Adds a number if there is a file with this name already."""
    number, free = 1, path
    while free.exists():
        number += 1
        free = path.with_stem(f"{path.stem} {number}")
    return free


def keep_pictures(bundle, pictures):
    """Copies the pictures of a run out of its result bundle and shows them."""
    with tempfile.TemporaryDirectory() as folder:
        if xcresult("export", "attachments", "--path", bundle, "--output-path", folder) is None:
            return
        manifest = pathlib.Path(folder, "manifest.json")
        if not manifest.exists():
            return
        pictures.mkdir(parents=True, exist_ok=True)
        for test in json.loads(manifest.read_text()):
            for item in test.get("attachments", []):
                file = pathlib.Path(folder, item["exportedFileName"])
                if file.suffix.lower() not in (".png", ".jpg", ".jpeg", ".heic", ".txt"):
                    continue
                # Xcode adds a number and a UUID to the name given in the test.
                name = re.sub(r"_\d+_[0-9A-F-]{36}(?=\.\w+$)", "", item["suggestedHumanReadableName"])
                kept = unused(pictures / re.sub(r"[^\w .-]", "-", name))
                shutil.copy(file, kept)
                tell(kept) if file.suffix.lower() == ".txt" else show(kept)


def main():
    """Reads the log first, then the result bundle."""
    if sys.argv[1] == "--pictures-from":
        unpack(pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3]))
        return
    bundle, log, pictures = sys.argv[1], pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])

    lines = log.read_text(errors="replace").splitlines()
    for line in dict.fromkeys(line for line in lines if TROUBLE.search(line)):
        print(line[:600])

    tests = xcresult("get", "test-results", "tests", "--path", bundle)
    if tests is None:
        print("There is no test report. The end of the build log:")
        print("\n".join(line[:400] for line in lines[-40:]))
        return
    for root in json.loads(tests).get("testNodes", []):
        for path, case in cases(root):
            print(f"{case.get('result', '?'):8} {case.get('duration', ''):>9}  {' / '.join(path[-2:])}")
            for message in messages(case):
                print(f"         {message[:3000]}")
    keep_pictures(bundle, pictures)


if __name__ == "__main__":
    main()
