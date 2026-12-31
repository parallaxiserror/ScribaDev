// Run on a trusted builder, never on input from the installation directory.
import { readFileSync, writeFileSync, mkdirSync, copyFileSync } from 'node:fs';
import { join } from 'node:path';
import { createHash, createPrivateKey, createPublicKey, generateKeyPairSync, sign, verify } from 'node:crypto';

const [input, output, trust] = process.argv.slice(2);
if (!input || !output || !trust) throw Error('Usage: node tools/blood-cuda.mjs BUILD/cuda OUTPUT TRUST.blood');
const release = 'blood-cuda-ggml182-r1';
const names = ['ggml-cuda.dll', 'cudart64_13.dll', 'cublasLt64_13.dll', 'cublas64_13.dll'];
const expected = ['', 'c159ce7fddfbcbdc87b91502c8c1d85a882204ed898300eccdff3d5e1093a773',
    'b956f770feb0005a087a7c8f7becf0c2f51496997dc4bbc3080f4a4feee16a03',
    '5add17ca3a604bc2ab87dae529bfeee92d03ff02d080356a8a063c8cda59d935'];
const files = names.map((name,i) => {
    const data = readFileSync(join(input,name));
    const hash = createHash('sha256').update(data).digest('hex');
    if (i && expected[i] !== hash) throw Error('Unexpected NVIDIA runtime '+name);
    if (data.toString('ascii',0,2) !== 'MZ' || data.readUInt16LE(data.readUInt32LE(60)+4) !== 0x8664) throw Error(name);
    return {name,bytes:data.length,sha256:hash};
});
// One release-specific root by default. Only the raw public key is persisted.
// CI may use an Ed25519 PKCS#8 key provided by the component maintainer.
const key = process.env.SCRIBA_CUDA_SIGNING_KEY
    ? createPrivateKey(process.env.SCRIBA_CUDA_SIGNING_KEY)
    : generateKeyPairSync('ed25519').privateKey;
if (key.asymmetricKeyType !== 'ed25519') throw Error('Expected Ed25519');
const pub = createPublicKey(key);
const message = Buffer.from(JSON.stringify({release,platform:'windows-x64',abi:'whisper-1.8.2',cuda:'13.5.1',files})+'\n');
const signature = sign(null,message,key);
if (!verify(null,message,pub,signature)) throw Error('Invalid signature');
const bytes = Buffer.from(pub.export({format:'jwk'}).x,'base64url');
mkdirSync(output,{recursive:true});
writeFileSync(join(output,'manifest.json'),message);
writeFileSync(join(output,'manifest.sig'),signature);
copyFileSync(join(input,names[0]),join(output,names[0]));
copyFileSync(join(input,'../_deps/scriba_whisper-src/LICENSE'),join(output,'whisper.LICENSE'));
writeFileSync(trust, 'namespace scriba_cli\n\n// Generated from the verified CUDA component. Never distribute a signing key.\nfn cuda_root() -> [u8; 32] { ['+[...bytes].join(',')+'] }\n');
console.log(message.toString());
