import { generateKeyPairSync } from "node:crypto";
import { writeFileSync } from "node:fs";
const [priv, pub] = process.argv.slice(2);
const k = generateKeyPairSync("rsa", { modulusLength: 2048, publicKeyEncoding: { type: "spki", format: "pem" }, privateKeyEncoding: { type: "pkcs8", format: "pem" } });
writeFileSync(priv, k.privateKey, { mode: 0o600 });
writeFileSync(pub, k.publicKey);
