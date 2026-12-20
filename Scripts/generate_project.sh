#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate
python3 - <<'PY'
from pathlib import Path
p = Path("Humidor.xcodeproj/project.pbxproj")
text = p.read_text()
needle = "INFOPLIST_FILE = Humidor/Info.plist;"
repl = "INFOPLIST_FILE = Humidor/Info.plist;\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Humidor/Humidor.entitlements;"
if "CODE_SIGN_ENTITLEMENTS" not in text:
    p.write_text(text.replace(needle, repl))
    print("Patched CODE_SIGN_ENTITLEMENTS")
else:
    print("Entitlements already present")
PY
echo "Open Humidor.xcodeproj in Xcode to build."
