#!/bin/bash
# Prints a git tree ID for the files as they are now, including new ones (ignored files are left
# out). Doesn't change the files, the index or any branch. Compare two with: git diff <old> <new>
set -e
cd "$(git rev-parse --show-toplevel)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$(git rev-parse --git-path index)" "$tmp/index"
export GIT_INDEX_FILE="$tmp/index"
git add -A
git write-tree
