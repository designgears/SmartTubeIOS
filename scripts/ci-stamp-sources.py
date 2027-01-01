#!/usr/bin/env python3
"""Give every checked-out file a modification time made from its content.

A checkout stamps all files with the current time, so a restored .build looks out of date and
everything is compiled again. With these times, only files whose content changed look changed.
"""
import os
import subprocess

for entry in subprocess.check_output(["git", "ls-files", "-sz"]).decode().split("\0"):
    if entry:
        info, path = entry.split("\t", 1)
        mode, blob, _ = info.split()
        if mode != "120000" and os.path.isfile(path):  # a symlink would stamp its target
            # 1971 to 1979: always older than the build, as the compiler expects.
            seconds = 31_536_000 + int(blob[:7], 16)
            os.utime(path, (seconds, seconds))
