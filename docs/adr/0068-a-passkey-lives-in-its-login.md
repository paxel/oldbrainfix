# A passkey lives in its Login and syncs with it

Amends ADR 0064. "And as a passkey, to keep all their data together for old people" (obf-1198, #522): the phone is a passkey provider on Android 14 and later and on iOS (Q35); a passkey's private key lives in its Login and syncs end to end with it (Q35); the desktop only shows that a Login has one (Q35); every use asks for the fingerprint, the face or the device PIN (obf-1197). The Dart core makes, finds and signs with passkeys (`passkeys.dart`); the Rust core reads only which passkeys a Login holds (`logins.rs`), as it did since obf-1195.

## The value

A passkey lies in the field `login:passkey@<credential id>` of its Login's Note (ADR 0064), the credential id in base64url without padding, 16 random bytes for one made here. Its value is one JSON object, keys sorted, bytes in base64url without padding:

```json
{"created":"2026-03-01T09:00:00.000Z","privateKey":"…","rpId":"example.com","userDisplayName":"Emil","userHandle":"AQ","userName":"emil@example.org"}
```

- `rpId`: the site's id, trimmed, its ASCII letters in lower case: a host alone, without white space, control characters, `/`, `\`, `?`, `#`, `@` and `:`, since it may become a Login's name and address.
- `userHandle`: the account's id at the site (`user.id`), 1 to 64 bytes.
- `userName`: the account's name at the site (`user.name`), as the site gave it; `userDisplayName` its name to show, left out when the site gave none.
- `privateKey`: the P-256 private key, the scalar as 32 bytes big-endian, from 1 to the curve's order less 1.
- `created`: when it was made, by the store's clock, ISO 8601 in UTC.

A value that is no such object, lacks one of these keys, holds one of the wrong type, a key or handle of the wrong length or a time that is not UTC, or sits under an id that is no base64url without padding of 1 to 1023 bytes, is no passkey (`Passkey.parse` gives null, never throws): it is neither offered nor used, though `Login.passkeys` still lists its id, so the person sees that something is there. Other keys are left for a later version. The algorithm is ES256 (COSE -7) for every passkey; a key of another algorithm would come under a key of another name than `privateKey`, which this version reads as no passkey rather than signing with the wrong curve.

Removing a passkey writes its field null, as every field of a Login is removed. Each passkey is a field of its own, so two passkeys made on two Devices at once both stay.

## Making one

The site's request comes as the JSON of PublicKeyCredentialCreationOptions (WebAuthn level 3), which Android's Credential Manager hands the app as a string; the core reads it (`PasskeyCreationOptions.parse`). `rp.id` names the site, or else the host of the caller's origin when that is a web address of `https`, refused when it is no host alone (above); `pubKeyCredParams` must name `public-key` with `alg` -7, or name none, which the spec reads as ES256 and RS256; anything else is refused (`PasskeyRefused`, `PasskeyProblem`). When a passkey of `excludeCredentials` is held for the site, the request is refused as excluded.

The passkey goes into a Login (`Passkeys.create`, `createFor`), as the log holds it, a pending set shown left out: a Login neither trashed, merged nor a Plain Note again whose username is the account's name (trimmed, ASCII letters in any case) and one of whose addresses has the site as its host (as `hostOfAddresses` reads it, in lower case, `www.` and dots at its end left out); among several, one this Device may change, then one holding a passkey of that account, then the newest captured. When the Logins that match may none of them be changed here (a Member's view of another person's Login in a Shared Area), the request is refused (`StateError`): the passkey is not made beside a Login the person sees as the right one. Without a match, a new Login is made in Unsorted, named after the site, with the account's name as its username (none when the name is empty or of more than one line, as a Login's field holds one) and `https://<rpId>` as its address, as a Login of a Pack lands (ADR 0064, `LoginFields`). A passkey of the same site and account in that Login is removed in the same batch: the site has replaced it.

## The bytes

- **authenticatorData** (WebAuthn level 3, 6.1): the SHA-256 of the rpId, the flags, the sign count as 4 bytes, and on creation the attested credential data: the AAGUID, the id's length as 2 bytes, the id and the COSE_Key `{1: 2, 3: -7, -1: 1, -2: x, -3: y}`.
- **Flags**: user present, user verified, backup eligible and backed up, and on creation attested credential data: 0x5D on creation, 0x1D on a sign-in. The passkey syncs end to end with its Login from the moment it is written, so it is eligible and backed up at once; user verified because the app asks for the fingerprint, the face or the PIN before it calls the core (obf-1197).
- **Sign count 0**, always. The same passkey signs on several Devices, and a count kept in a latest-wins field would go back and forth; 0 tells the site that the authenticator keeps no count, which WebAuthn allows.
- **AAGUID of 16 zero bytes** and **attestation `none`** (`{"fmt": "none", "attStmt": {}, "authData": …}`): no attestation key exists to sign with, and an AAGUID would only name the app to the site.
- **CBOR** in CTAP2's canonical form: integers and lengths in their shortest head, map keys by major type, then length, then bytes (`PasskeyBytes.cbor`).
- **The signature**: ECDSA over SHA-256 of authenticatorData followed by the clientDataHash, in DER, its k by RFC 6979, so the same bytes give the same signature on every Device; s is not made low.
- **clientDataJSON**: when the caller gives the clientDataHash (a browser), it is signed as given and the response's `clientDataJSON` is `{}`, which the browser replaces with its own. Otherwise the core writes it for the caller's origin, `{"type":…,"challenge":…,"origin":…,"crossOrigin":false}` in that order and escaped as the spec's serialization says, and hashes it.

The responses are the JSON of `PublicKeyCredential.toJSON()`, keys sorted, as Credential Manager takes them: `id` and `rawId`, `type` `public-key`, `authenticatorAttachment` `platform`, `clientExtensionResults` `{}`, and `response` with `clientDataJSON`, `attestationObject`, `authenticatorData`, `publicKey` (the SubjectPublicKeyInfo in DER), `publicKeyAlgorithm` -7 and `transports` `["internal","hybrid"]` on creation, and `clientDataJSON`, `authenticatorData`, `signature` and `userHandle` on a sign-in. Kotlin passes strings in and out and builds nothing.

## Signing in

`Passkeys.forRp` lists the passkeys of a site, those of the request's `allowCredentials` alone when it names any, newest first, each with its Login's Note, its name as it shows and the account's name. `assertion` (`assertionFor`) signs with the passkey of the id and site asked for. Both read only:

- the Logins neither trashed nor merged and Logins still, as ADR 0064 says the passkeys of a Note made Plain again are not used;
- what the log holds: a passkey in a pending set shown (ADR 0022) is neither offered nor used before it is accepted;
- the passkey of that site: one of another site's rpId is never used, whatever Login it lies in, since the site's id is what the signature binds.

Locked Areas are not left out: the app asks for the fingerprint or PIN before it asks the core, as Autofill does (obf-1197).

## Who may write a passkey

A passkey is a field of its Login and is written as the Login is: by its author or a Manager of its Area (ADR 0013), and what another person's Device writes counts only as those roles allow; no rule beyond the Area's applies, as ADR 0064 decided for every secret of a Login. A Member's passkey written on another person's Login is in the log and counts for nothing: it is neither offered nor used (tested in `passkeys_test.dart`). A Manager who could plant a passkey of an account of their own could as well change the username and password; the passkey gives them nothing more, and its site is bound by the signature, so a passkey planted under another site's Login signs only for the site it names.

## Where the key goes

The private key never leaves its field: it lies in the log, sealed under the Area's key as every field (ADR 0003, 0012), and travels with sync, the shared folder, bundles and Backups (ADR 0016), which hold the log whole. It goes into no export: `loginExportText`, `LoginFields` (a Pack, a Sent Item, the vault) and AXT records carry no passkey, with or without "Include them" (ADR 0064, Exports), and the cores never print it (`Passkey.toString`). Ask's tools say only whether a Login has a passkey (`hasPasskey`), Search reads none, and the History lists no change of a passkey: it reads only the username, addresses, password and one-time code of a Login (`note_history.dart`). No field of a Login is a Conflict unit (ADR 0011), so no Conflict screen shows one.

## Considered Options

- The key in the platform's own keystore, synced by Google or Apple (rejected, Q35: the data of the person stays together and with Old Brain Fix's own end-to-end sync).
- A counter per passkey (rejected: it cannot count right across Devices that sign apart; 0 says no count is kept).
- An attestation of the app's own (rejected: it would need a key to protect in the app and would only tell the site which app holds the passkey).
- The flags BE and BS off (rejected: the passkey is synced and backed up from the start, and a site may refuse to offer a password-less sign-in for one that is not).
- All passkeys of a Login in one JSON value (rejected, as for the fields of a Login: two passkeys made on two Devices at once would meet as one value and one would be lost).
- A new Login for every passkey (rejected: the person keeps the password and the passkey of one account in one Login).
- Making a new Login beside a matching one this Device may not change (rejected: the person would find two Logins for one account, one of them in the Shared Area without the passkey).
- Offering passkeys from a pending set shown (rejected: a pending change is not stored until accepted, and nothing passed on or trusted reads it).
- Signing with a passkey for any site of its Login's addresses (rejected: the site the passkey was made for is the one it signs for).

## Consequences

- A Login holds its passkeys on every Device of the person; the phone signs with them, the desktop shows only that there is one.
- A Login made Plain again, trashed or merged keeps its passkeys in the log but offers none until it is a Login in the lists again; a Login merged into another is no longer offered. Grooming therefore never proposes to merge a Login holding a passkey (ADR 0067).
- A passkey removed by mistake, or replaced by a newer one of the same account, stays in the log.
- Notes added from a Backup (#285, ADR 0043) are copies made through a Pack, which carries a Login's fields but no passkey (`LoginFields`), so they come back without their passkeys; a whole restore keeps them, as it keeps the log.
- A version before obf-1198 keeps the fields and shows only that the Login has a passkey.

## Changes to earlier decisions

- ADR 0064: the value of `login:passkey@<credential id>` is the passkey's JSON above; the History lists no change of a passkey; passkeys never go with an export, "Include them" or not.
