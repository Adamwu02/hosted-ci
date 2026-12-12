#!/bin/bash
# 在已 checkout 的仓库根目录运行。需要环境变量 OPEN_KEY。解开后删除密文和口令文件。
# 按编号连续拼接：从 0 起直到第一个缺失；忽略更高编号的残留旧分片。
set +x
set -euo pipefail
: "${OPEN_KEY:?}"
echo "::add-mask::$OPEN_KEY"
TMP="${RUNNER_TEMP:-/tmp}"
if base64 -d </dev/null 2>/dev/null; then B64DEC=(base64 -d); else B64DEC=(base64 -D); fi
declare -A HAVE=()
for f in src.enc.part*; do
  [[ -e "$f" ]] || continue
  [[ -s "$f" ]] || continue
  if [[ "$f" =~ ^src\.enc\.part([0-9]+)$ ]]; then
    HAVE["$((10#${BASH_REMATCH[1]}))"]=1
  fi
done
parts=()
i=0
while [[ -n "${HAVE[$i]+x}" ]]; do
  f=""
  for cand in src.enc.part$(printf "%03d" "$i") src.enc.part$(printf "%02d" "$i") src.enc.part$i; do
    if [[ -s "$cand" ]]; then f="$cand"; break; fi
  done
  if [[ -z "$f" ]]; then
    for cand in src.enc.part*; do
      [[ -s "$cand" ]] || continue
      if [[ "$cand" =~ ^src\.enc\.part([0-9]+)$ ]] && [[ "$((10#${BASH_REMATCH[1]}))" -eq "$i" ]]; then
        f="$cand"; break
      fi
    done
  fi
  [[ -n "$f" ]] || { echo "missing part file for index $i" >&2; exit 1; }
  parts+=("$f")
  i=$((i + 1))
done
if [[ ${#parts[@]} -eq 0 ]]; then
  echo "没有找到 src.enc.part0*" >&2
  exit 1
fi
echo "unlock parts: ${#parts[@]} (index 0..$((i - 1)))"
cat "${parts[@]}" | "${B64DEC[@]}" > "$TMP/src.enc"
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
