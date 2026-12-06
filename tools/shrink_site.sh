#!/bin/sh
# Shrink the site's scripts before publishing (smaller downloads, same code). Each file is checked after shrinking;
# if anything goes wrong, the original stays. The repo keeps the readable versions.
cd "$(dirname "$0")/../site" || exit 0
for f in *.js; do
  [ -f "$f" ] || continue
  if npx --yes terser@5 "$f" --compress --mangle --output "/tmp/shrink-$f" >/dev/null 2>&1 && node --check "/tmp/shrink-$f" 2>/dev/null; then
    before=$(wc -c < "$f"); after=$(wc -c < "/tmp/shrink-$f")
    if [ "$after" -gt 0 ] && [ "$after" -lt "$before" ]; then
      mv "/tmp/shrink-$f" "$f"
      echo "$f: $before -> $after bytes"
    fi
  else
    echo "$f: left as it is (couldn't shrink it)"
  fi
done
exit 0
