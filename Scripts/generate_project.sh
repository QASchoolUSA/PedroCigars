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
    text = text.replace(needle, repl)
    print("Patched CODE_SIGN_ENTITLEMENTS")
else:
    print("Entitlements already present")
old_host = 'TEST_HOST = "$(BUILT_PRODUCTS_DIR)/Humidor.app/Humidor";'
new_host = 'TEST_HOST = "$(BUILT_PRODUCTS_DIR)/PedroCigars.app/PedroCigars";'
if old_host in text:
    text = text.replace(old_host, new_host)
    print("Patched TEST_HOST for PedroCigars.app")
p.write_text(text)
PY
echo "Open Humidor.xcodeproj in Xcode to build."
