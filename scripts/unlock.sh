#!/bin/bash
# 在已 checkout 的仓库根目录运行。需要环境变量 OPEN_KEY。
# 0.61.0 改为从阿里云香港 OSS 临时缓存目录拉取加密源码包并校验 SHA-256 后解密。
set +x
set -euo pipefail
: "${OPEN_KEY:?}"
echo "::add-mask::$OPEN_KEY"
TMP="${RUNNER_TEMP:-/tmp}"
SRC_URL="https://zaian-releases-hk.oss-cn-hongkong.aliyuncs.com/_ci-cache/0.61.0-domain/src.enc"
SRC_SHA="5f76410ec736f308e61d5778aed71a7d071c88c11b956453d5f11266f9ac132b"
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
node -e 'const fs=require("fs"),path=require("path");const d="desktop/ci/fixtures";if(fs.existsSync(d))for(const f of fs.readdirSync(d))if(f.endsWith(".b64")){const p=path.join(d,f);fs.writeFileSync(p.slice(0,-4),Buffer.from(fs.readFileSync(p,"utf8"),"base64"));fs.unlinkSync(p);}'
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
  KB64=$(base64 < .tauri-updater.key | tr -d '\r\n')
  echo "::add-mask::$KB64"
  if [ -n "${GITHUB_ENV:-}" ]; then
    echo "TAURI_SIGNING_PRIVATE_KEY=$KB64" >> "$GITHUB_ENV"
  fi
  unset KB64
  rm -f .tauri-updater.key
fi
