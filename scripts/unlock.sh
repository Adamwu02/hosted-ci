#!/bin/bash
# 在已 checkout 的仓库根目录运行。需要环境变量 OPEN_KEY。解开后删除密文和口令文件。
# 按编号连续拼接：从 0 起直到第一个缺失（优先三位文件名）；兼容 macOS bash 3.2。
set +x
set -euo pipefail
: "${OPEN_KEY:?}"
echo "::add-mask::$OPEN_KEY"
TMP="${RUNNER_TEMP:-/tmp}"
if base64 -d </dev/null 2>/dev/null; then B64DEC=(base64 -d); else B64DEC=(base64 -D); fi
parts=()
i=0
while :; do
  f=""
  for cand in "v060.enc.part$(printf '%03d' "$i")" "v060.enc.part$(printf '%02d' "$i")" "v060.enc.part$i"; do
    if [ -s "$cand" ]; then f="$cand"; break; fi
  done
  if [ -z "$f" ]; then
    break
  fi
  parts+=("$f")
  i=$((i + 1))
done
if [ "${#parts[@]}" -eq 0 ]; then
  echo "没有找到 v060.enc.part0*" >&2
  exit 1
fi
echo "unlock parts: ${#parts[@]} (index 0..$((i - 1)))"
cat "${parts[@]}" | "${B64DEC[@]}" > "$TMP/src.enc"
node scripts/box-crypt.mjs dec "$TMP/src.enc" "./src.tar.gz"
rm -f "$TMP/src.enc" v060.enc.part*
tar -xzf "./src.tar.gz"
rm -f "./src.tar.gz"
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
