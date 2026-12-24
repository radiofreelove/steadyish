"""Prints what an iOS test run found and keeps its pictures.

    python3 tool/ios_report.py RESULT.xcresult XCODEBUILD.log PICTURE_FOLDER

A build error is in the log. A test failure is in the result bundle. Both end up
here in plain text, so nobody has to download anything to see what broke.
"""

import json
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

TROUBLE = re.compile(r"\b(error|warning): |\*\* \w[\w ]* FAILED|Testing failed")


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


def keep_pictures(bundle, pictures):
    """Copies the pictures of a run out of its result bundle."""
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
                shutil.copy(file, pictures / re.sub(r"[^\w .-]", "-", name))


def main():
    """Reads the log first, then the result bundle."""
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
