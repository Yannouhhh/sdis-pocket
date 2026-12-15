// Verrouillage par Face ID / Touch ID / code de l'appareil via WebAuthn (clé d'accès locale).
// Remarque : il s'agit d'un verrou d'accès à l'interface ; les données restent dans le
// stockage du navigateur, lui-même protégé par le chiffrement de l'iPhone.
import { getSetting, setSetting } from '../db/db';

const b64 = (buf: ArrayBuffer) => btoa(String.fromCharCode(...new Uint8Array(buf)));
const unb64 = (s: string) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
const challenge = () => crypto.getRandomValues(new Uint8Array(32));

export async function biometricAvailable(): Promise<boolean> {
  try {
    return !!window.PublicKeyCredential && await PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable();
  } catch { return false; }
}

export async function enableLock(): Promise<boolean> {
  const cred = await navigator.credentials.create({
    publicKey: {
      challenge: challenge(),
      rp: { name: 'SDIS Pocket' },
      user: { id: crypto.getRandomValues(new Uint8Array(16)), name: 'sdis-pocket', displayName: 'SDIS Pocket' },
      pubKeyCredParams: [{ type: 'public-key', alg: -7 }, { type: 'public-key', alg: -257 }],
      authenticatorSelection: { authenticatorAttachment: 'platform', userVerification: 'required', residentKey: 'preferred' },
      timeout: 60_000,
      attestation: 'none'
    }
  }) as PublicKeyCredential | null;
  if (!cred) return false;
  await setSetting('lockCredential', b64(cred.rawId));
  await setSetting('lockEnabled', true);
  return true;
}

export async function disableLock() {
  await setSetting('lockEnabled', false);
  await setSetting('lockCredential', null);
}

export async function unlock(): Promise<boolean> {
  const id = await getSetting<string | null>('lockCredential', null);
  if (!id) return true;
  try {
    const res = await navigator.credentials.get({
      publicKey: {
        challenge: challenge(),
        allowCredentials: [{ type: 'public-key', id: unb64(id) }],
        userVerification: 'required',
        timeout: 60_000
      }
    });
    return !!res;
  } catch { return false; }
}
