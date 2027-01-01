#!/bin/sh
# Stages a Margin Tools test build for copying into a tester's AddOns folder (used by Claude with the desktop bridge).
#   sh tools/stage_test_build.sh [branch]      builds from <branch> (default main) with today's prices
# Steps it does in one go: run the "Build test copy" workflow, wait for it, fetch the test-build branch, run the
# addon tests on it, and put the files in /mnt/user-data/outputs/testbuild/MarginScanner, checking every copy.
# It prints the file list; the copy to the PC (device_commit_files) is the only step left.
set -e
BRANCH="${1:-main}"
cd "$(dirname "$0")/.."
OUT=/mnt/user-data/outputs/testbuild

echo "== Building a test copy from $BRANCH"
gh workflow run test-build.yml --ref "$BRANCH"
sleep 6
RID=$(gh run list --workflow test-build.yml -L 1 --json databaseId -q '.[0].databaseId')
gh run watch "$RID" --exit-status > /dev/null
echo "Build $RID: $(gh run view "$RID" --json conclusion -q .conclusion)"

echo "== Fetching it"
rm -rf /tmp/tb && mkdir -p /tmp/tb
git fetch -q origin test-build
git --work-tree=/tmp/tb checkout FETCH_HEAD -- MarginScanner
git reset -q
grep '^## Version' /tmp/tb/MarginScanner/MarginScanner.toc

echo "== Testing it"
rm -rf /tmp/tbtest && mkdir -p /tmp/tbtest/addon
cp -r tests /tmp/tbtest/
cp -r /tmp/tb/MarginScanner /tmp/tbtest/addon/
cp -r addon/MarginCultivate addon/MarginReals /tmp/tbtest/addon/ 2>/dev/null || true   # (their tests load them too)
python3 /tmp/tbtest/tests/run.py addon

echo "== Staging it"
rm -rf "$OUT" && mkdir -p "$OUT"
cp -r /tmp/tb/MarginScanner "$OUT/"
sleep 9   # staged files take a moment to be readable
bad=0
for f in $(cd /tmp/tb/MarginScanner && find . -type f | sed 's|^\./||'); do
  cmp -s "/tmp/tb/MarginScanner/$f" "$OUT/MarginScanner/$f" || { echo "NOT READY: $f"; bad=1; }
done
[ $bad -eq 0 ] || { echo "Some files didn't stage; run again."; exit 1; }
echo "== Ready to copy (stagedPath -> AddOns\\MarginScanner\\...):"
(cd "$OUT/MarginScanner" && find . -type f -name '*.lua' -o -type f -name '*.toc' | sed 's|^\./||' | sort)
