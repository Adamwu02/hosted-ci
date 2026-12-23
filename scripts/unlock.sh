#!/bin/bash
# 在已 checkout 的仓库根目录运行。需要环境变量 OPEN_KEY。
# v0.63.0 从阿里云香港 OSS 临时中转目录 tmp-ci-v0630/ 拉取加密源码包并校验 SHA-256 后解密。
set +x
set -euo pipefail
: "${OPEN_KEY:?}"
echo "::add-mask::$OPEN_KEY"
TMP="${RUNNER_TEMP:-/tmp}"
SRC_URL="https://zaian-releases-hk.oss-cn-hongkong.aliyuncs.com/tmp-ci-v0630/zaian-0634-src.tar.gz.enc"
SRC_SHA="892f84acf9cea850f9ffbb6d8004bbac6d4ef77389c6b1738f087fa4c6adf3c7"
curl -fsSL --retry 3 --connect-timeout 30 --max-time 600 -o "$TMP/src.enc" "$SRC_URL"
node -e '
const fs=require("fs"),c=require("crypto");
const h=c.createHash("sha256").update(fs.readFileSync(process.argv[1])).digest("hex");
if(h!==process.argv[2]){console.error("src.enc sha256 mismatch:",h,"!=",process.argv[2]);process.exit(1);}
console.log("src.enc sha256 OK:",h);
' "$TMP/src.enc" "$SRC_SHA"
node scripts/box-crypt.mjs dec "$TMP/src.enc" "./src.archive"
rm -f "$TMP/src.enc"
PYBIN="$(command -v python3 || command -v python)"
"$PYBIN" -c 'import sys, tarfile; tarfile.open(sys.argv[1]).extractall(".")' "./src.archive"
rm -f "./src.archive"
if [ -f .ci-seal-pass ]; then
  SEAL_PASS=$(cat .ci-seal-pass)
  echo "::add-mask::$SEAL_PASS"
  rm -f .ci-seal-pass
  if [ -n "${GITHUB_ENV:-}" ]; then
    echo "SEAL_PASS=$SEAL_PASS" >> "$GITHUB_ENV"
  fi
  export SEAL_PASS
fi
if [ -f .tauri-updater.key ]; then
  KB64=$(openssl base64 -A < .tauri-updater.key)
  echo "::add-mask::$KB64"
  if [ -n "${GITHUB_ENV:-}" ]; then
    echo "TAURI_SIGNING_PRIVATE_KEY=$KB64" >> "$GITHUB_ENV"
    echo "TAURI_SIGNING_PRIVATE_KEY_PASSWORD=" >> "$GITHUB_ENV"
  fi
  unset KB64
  rm -f .tauri-updater.key
fi
