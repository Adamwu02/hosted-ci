// AES-256-GCM 大文件加解密。口令只从环境变量 OPEN_KEY 读取，不打印。
// 用法：OPEN_KEY=... node box-crypt.mjs enc <明文> <密文>
//       OPEN_KEY=... node box-crypt.mjs dec <密文> <明文>
import { readFileSync, writeFileSync } from "node:fs";
import { scryptSync, randomBytes, createCipheriv, createDecipheriv } from "node:crypto";
const [mode, src, out] = process.argv.slice(2);
const pass = (process.env.OPEN_KEY || "").trim();
if (pass.length < 20) { console.error("missing key"); process.exit(1); }
if (mode === "enc") {
  const salt = randomBytes(16), iv = randomBytes(12);
  const c = createCipheriv("aes-256-gcm", scryptSync(pass, salt, 32), iv);
  const body = Buffer.concat([c.update(readFileSync(src)), c.final()]);
  writeFileSync(out, Buffer.concat([Buffer.from("ZB1"), salt, iv, c.getAuthTag(), body]));
} else if (mode === "dec") {
  const b = readFileSync(src);
  if (b.subarray(0, 3).toString() !== "ZB1") { console.error("bad magic"); process.exit(1); }
  const salt = b.subarray(3, 19), iv = b.subarray(19, 31), tag = b.subarray(31, 47);
  const d = createDecipheriv("aes-256-gcm", scryptSync(pass, salt, 32), iv);
  d.setAuthTag(tag);
  writeFileSync(out, Buffer.concat([d.update(b.subarray(47)), d.final()]), { mode: 0o600 });
} else { console.error("usage: enc|dec"); process.exit(1); }
