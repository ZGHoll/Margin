"""Margin's colours live in design/tokens.json; the addon (MarginUI.THEMES) and the site (style.css) must match them.
Fix a failure with: python3 tools/tokens.py --write"""
import os, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
r = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "tokens.py"), "--check"], capture_output=True, text=True)
print(r.stdout.strip().splitlines()[-1] if r.stdout.strip() else r.stderr.strip())
if r.returncode:
    print(r.stdout)
    print("FAIL: the addon or the site has drifted from design/tokens.json")
    sys.exit(1)
print("test_tokens.py: ok")
