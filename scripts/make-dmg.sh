#!/bin/bash
# 배포용 dist/LassoCap.dmg 를 만든다.
# - 개인 인증서 정보가 들어가지 않게 ad-hoc 서명
# - 열면 LassoCap.app 과 Applications 바로가기가 보이는 DMG
set -euo pipefail
cd "$(dirname "$0")/.."

SIGN_IDENTITY=- scripts/make-app.sh

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto dist/LassoCap.app "$STAGE/LassoCap.app"
ln -s /Applications "$STAGE/Applications"
rm -f dist/LassoCap.dmg
hdiutil create -volname LassoCap -srcfolder "$STAGE" -ov -format UDZO dist/LassoCap.dmg >/dev/null
echo "완료: dist/LassoCap.dmg"
