#!/usr/bin/env bash
# Installs the pinned `just` and `swiftlint` releases for CI, checksum-verified, without Homebrew
# (`brew install` took longer than every check it was there to serve).
#
#   scripts/ci-install-tools.sh just [swiftlint]
set -euo pipefail

dir="${RUNNER_TEMP:-$(mktemp -d)}/ci-tools"
mkdir -p "$dir"

just=https://github.com/casey/just/releases/download/1.60.0/just-1.60.0
swiftlint=https://github.com/realm/SwiftLint/releases/download/0.65.1

fetch() { # URL SHA256 FILE
    curl -fsSL --retry 3 -o "$dir/$3" "$1"
    echo "$2  $dir/$3" | shasum -a 256 -c - >/dev/null
}

for tool in "$@"; do
    case "$tool-$(uname -s)-$(uname -m)" in
        just-Darwin-arm64)
            fetch "$just-aarch64-apple-darwin.tar.gz" e106705404a9d8a6309378437503bc32d5e81c60afb194996ea8079f0936debd just.tgz
            tar -xzf "$dir/just.tgz" -C "$dir" just ;;
        just-Darwin-x86_64)
            fetch "$just-x86_64-apple-darwin.tar.gz" b6eb1eac785f2cde6257b5414848e45402151b491ca1fa18db622c7c8554eb77 just.tgz
            tar -xzf "$dir/just.tgz" -C "$dir" just ;;
        just-Linux-x86_64)
            fetch "$just-x86_64-unknown-linux-musl.tar.gz" c8f0c3c43a4ad4061857a491dce23427f2828f24cff2ebb6dd8d8024ba79a131 just.tgz
            tar -xzf "$dir/just.tgz" -C "$dir" just ;;
        swiftlint-Darwin-*)
            fetch "$swiftlint/portable_swiftlint.zip" c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0 swiftlint.zip
            unzip -qo "$dir/swiftlint.zip" swiftlint -d "$dir" ;;
        swiftlint-Linux-x86_64)
            fetch "$swiftlint/swiftlint_linux_amd64.zip" caeed6f4a679c35539ffaf124f6c4ab4a8416917f7d8796279dc52b74026059d swiftlint.zip
            unzip -qo "$dir/swiftlint.zip" -d "$dir"
            # The plain build needs libxml2; the static one has no dependencies.
            if [ -f "$dir/swiftlint-static" ]; then mv -f "$dir/swiftlint-static" "$dir/swiftlint"; fi ;;
        *) echo "no pinned $tool for $(uname -sm)" >&2; exit 1 ;;
    esac
    chmod +x "$dir/$tool"
done

if [ -n "${GITHUB_PATH:-}" ]; then echo "$dir" >>"$GITHUB_PATH"; else echo "$dir"; fi
