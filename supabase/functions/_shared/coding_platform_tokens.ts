export type EncryptedCodingPlatformSecret = {
  ciphertext: string;
  iv: string;
};

const encoder = new TextEncoder();
const decoder = new TextDecoder();

function toBase64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary)
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/g, "");
}

function fromBase64Url(value: string): Uint8Array {
  const base64 = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = base64 + "=".repeat((4 - base64.length % 4) % 4);
  const binary = atob(padded);
  return Uint8Array.from(binary, (character) => character.charCodeAt(0));
}

async function encryptionKey(): Promise<CryptoKey> {
  const configured = Deno.env.get("CODING_PLATFORM_TOKEN_ENCRYPTION_KEY") ?? "";
  if (!configured) {
    throw new Error("The secure coding-platform token store is not configured.");
  }

  let raw: Uint8Array;
  try {
    raw = Uint8Array.from(atob(configured), (character) => character.charCodeAt(0));
  } catch {
    throw new Error("The secure coding-platform token key is invalid.");
  }
  if (raw.length !== 32) {
    throw new Error("The secure coding-platform token key must decode to 32 bytes.");
  }

  return await crypto.subtle.importKey(
    "raw",
    raw,
    { name: "AES-GCM" },
    false,
    ["encrypt", "decrypt"],
  );
}

export async function encryptCodingPlatformSecret(
  value: string,
  associatedData: string,
): Promise<EncryptedCodingPlatformSecret> {
  const key = await encryptionKey();
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const encrypted = await crypto.subtle.encrypt(
    {
      name: "AES-GCM",
      iv,
      additionalData: encoder.encode(associatedData),
    },
    key,
    encoder.encode(value),
  );
  return {
    ciphertext: toBase64Url(new Uint8Array(encrypted)),
    iv: toBase64Url(iv),
  };
}

export async function decryptCodingPlatformSecret(
  secret: EncryptedCodingPlatformSecret,
  associatedData: string,
): Promise<string> {
  const key = await encryptionKey();
  const decrypted = await crypto.subtle.decrypt(
    {
      name: "AES-GCM",
      iv: fromBase64Url(secret.iv),
      additionalData: encoder.encode(associatedData),
    },
    key,
    fromBase64Url(secret.ciphertext),
  );
  return decoder.decode(decrypted);
}
