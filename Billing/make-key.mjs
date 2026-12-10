import {generateKeyPairSync} from 'node:crypto';
import {writeFileSync} from 'node:fs';
if (!process.argv[2]) throw Error('Pass a new private-key file path on the merchant server.');
const {privateKey,publicKey}=generateKeyPairSync('ed25519');
writeFileSync(process.argv[2],privateKey.export({type:'pkcs8',format:'pem'}),{mode:0o600,flag:'wx'});
console.log('Public verification key for the app: '+Buffer.from(publicKey.export({format:'jwk'}).x,'base64url').toString('base64'));
