#!/usr/bin/env bash
# ينشر نسخة الويب على GitHub Pages (فرع gh-pages) — نفس أسلوب «نور وهدى».
# التشغيل من مجلد المشروع:  bash tool/deploy_pages.sh
set -euo pipefail
REPO="https://github.com/MohammedAlamer401/nisbati.git"
# MSYS_NO_PATHCONV يمنع Git Bash من تحويل "/nisbati/" إلى مسار ويندوز.
MSYS_NO_PATHCONV=1 flutter build web --release --no-web-resources-cdn --base-href "/nisbati/"
TMP="$(mktemp -d)"
cp -r build/web/. "$TMP"/
touch "$TMP/.nojekyll"
cd "$TMP"
git init -q -b gh-pages
git config core.autocrlf false
git add -A
git commit -q -m "Deploy web build"
git remote add origin "$REPO"
git push -f origin gh-pages
echo "https://mohammedalamer401.github.io/nisbati/"
