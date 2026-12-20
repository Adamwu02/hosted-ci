#!/bin/bash
# 在已 checkout 的仓库根目录运行。需要环境变量 OPEN_KEY。解开后删除密文和口令文件。
# 只拼接本次的 src.enc.part000 到 src.enc.part003，忽略仓库里残留的其他旧分片；兼容 macOS bash 3.2。
set +x
set -euo pipefail
: "${OPEN_KEY:?}"
echo "::add-mask::$OPEN_KEY"
TMP="${RUNNER_TEMP:-/tmp}"
if base64 -d </dev/null 2>/dev/null; then B64DEC=(base64 -d); else B64DEC=(base64 -D); fi
parts=()
for i in 0 1 2 3 4; do
  f="src.enc.part$(printf '%03d' "$i")"
  if [ ! -s "$f" ]; then
    if [ "$i" -lt 4 ]; then
      echo "缺少分片 $f" >&2
      exit 1
    fi
    break
  fi
  parts+=("$f")
done
echo "unlock parts: ${#parts[@]} (src.enc.part000 起)"
cat "${parts[@]}" | tr -d '\r' | "${B64DEC[@]}" > "$TMP/src.enc"
node scripts/box-crypt.mjs dec "$TMP/src.enc" "./src.archive"
rm -f "$TMP/src.enc" src.enc.part000 src.enc.part001 src.enc.part002 src.enc.part003 src.enc.part004
# 源码归档为 tar.xz（或 tar.gz），用 Python 标准库解开，不依赖系统 xz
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
  # tauri build 将 TAURI_SIGNING_PRIVATE_KEY 按 base64 解码为密钥文件全文；不设置密码变量
  KB64=$(base64 < .tauri-updater.key | tr -d '\r\n')
  echo "::add-mask::$KB64"
  if [ -n "${GITHUB_ENV:-}" ]; then
    echo "TAURI_SIGNING_PRIVATE_KEY=$KB64" >> "$GITHUB_ENV"
  fi
  unset KB64
  rm -f .tauri-updater.key
fi
