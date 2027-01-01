#!/usr/bin/env python3
"""Give every checked-out file and folder a modification time made from its content.

A checkout stamps everything with the current time, so a restored build looks out of date and
everything is compiled again. With these times, only what really changed looks changed. Folders
count too: Xcode compiles an asset catalog again when one of its folders has a new time.
"""
import hashlib
import os
import subprocess


def stamp(path, digest):
    # 1971 to 1979: always older than the build, as the compiler expects.
    seconds = 31_536_000 + int(digest[:7], 16)
    os.utime(path, (seconds, seconds))


folders = {}
for entry in subprocess.check_output(["git", "ls-files", "-sz"]).decode().split("\0"):
    if entry:
        info, path = entry.split("\t", 1)
        mode, blob, _ = info.split()
        if mode != "120000" and os.path.isfile(path):  # a symlink would stamp its target
            stamp(path, blob)
        folder = os.path.dirname(path)
        while folder:
            folders.setdefault(folder, hashlib.sha1()).update(entry.encode())
            folder = os.path.dirname(folder)

for folder, content in folders.items():
    if os.path.isdir(folder) and not os.path.islink(folder):
        stamp(folder, content.hexdigest())
