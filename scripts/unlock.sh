#!/bin/bash
# 在已 checkout 的仓库根目录运行。需要环境变量 OPEN_KEY。解开后删除密文和口令文件。
# 只拼接 src.enc.part00..part27，忽略仓库里残留的旧分片，避免 cat src.enc.part* 把新旧拼在一起。
set +x
set -euo pipefail
: "${OPEN_KEY:?}"
echo "::add-mask::$OPEN_KEY"
TMP="${RUNNER_TEMP:-/tmp}"
# macOS 的 base64 用 -D，Linux/Git Bash 用 -d
if base64 -d </dev/null 2>/dev/null; then B64DEC=(base64 -d); else B64DEC=(base64 -D); fi
parts=()
for i in $(seq 0 27); do
  f=$(printf 'src.enc.part%02d' "$i")
  test -s "$f"
  parts+=("$f")
done
cat "${parts[@]}" | "${B64DEC[@]}" > "$TMP/src.enc"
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
