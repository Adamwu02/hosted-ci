// 用 runner 私钥解开本机推来的开包密钥信封。不打印密钥。
import { privateDecrypt, constants } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
const [priv, box, out] = process.argv.slice(2);
const raw = Buffer.from(readFileSync(box, "utf8").trim(), "base64");
const key = privateDecrypt({ key: readFileSync(priv, "utf8"), padding: constants.RSA_PKCS1_OAEP_PADDING, oaepHash: "sha256" }, raw);
writeFileSync(out, key, { mode: 0o600 });
