#!/bin/bash
# 在已 checkout 的仓库根目录运行。需要环境变量 OPEN_KEY。解开后删除密文和口令文件。
set +x
set -euo pipefail
: "${OPEN_KEY:?}"
echo "::add-mask::$OPEN_KEY"
TMP="${RUNNER_TEMP:-/tmp}"
# macOS 的 base64 用 -D，Linux/Git Bash 用 -d
if base64 -d </dev/null 2>/dev/null; then B64DEC=(base64 -d); else B64DEC=(base64 -D); fi
cat src.enc.part* | "${B64DEC[@]}" > "$TMP/src.enc"
# 归档写到当前目录：Windows 上 GNU tar 会把 D:/path 当成「主机:文件」
node scripts/box-crypt.mjs dec "$TMP/src.enc" "./src.tar.gz"
rm -f "$TMP/src.enc" src.enc.part*
tar -xzf "./src.tar.gz"
rm -f "./src.tar.gz"
if [[ -f .ci-seal-pass ]]; then
  SEAL_PASS=$(cat .ci-seal-pass)
  echo "::add-mask::$SEAL_PASS"
  rm -f .ci-seal-pass
  if [[ -n "${GITHUB_ENV:-}" ]]; then
    echo "SEAL_PASS=$SEAL_PASS" >> "$GITHUB_ENV"
  fi
  export SEAL_PASS
fi
