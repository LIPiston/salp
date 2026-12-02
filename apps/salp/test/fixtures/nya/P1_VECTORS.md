# NyaTerm `.nya` P1 test vectors

`test/nya_snapshot_test.dart` contains only synthetic, deterministic vectors and
uses the P0 redb fixtures for container tests. No real `.nya` backup, password,
key or credential appears in the repository.

## Known-answer vectors

The fixed v2 and legacy envelopes use:

- password: `correct horse battery staple`
- plaintext: `NyaTerm P1 KAT plaintext`
- salt: `000102030405060708090a0b0c0d0e0f`
- nonce: `101112131415161718191a1b`

Generation procedure (outside the repository, not part of the app build):

1. Derive the v2 Argon2id key with `crypto.argon2Sync('argon2id', ...)`, using
   `memory: 19456`, `passes: 2`, `parallelism: 1`, `tagLength: 32`. Node 26's
   implementation was cross-checked against the RFC 9106 Argon2id vector.
2. Build the 50-byte header `NYASNAP\0 || 02 || 01 || 19456le || 2le || 1le ||
   salt || nonce` and encrypt with Node's `aes-256-gcm`, AAD = the full header.
3. For the two legacy vectors, use
   `nonce || AES-256-GCM(SHA-256(prefix || password))` with the prefixes
   `nyaterm-cloud-snapshot-v1:` and `dragonfly-cloud-snapshot-v1:`, no AAD.
4. Paste the resulting hex into the test constants.

The only OpenSSL command that was intentionally **not** used for the v2 key is
`openssl kdf ... ARGON2ID`: this OpenSSL build disagreed with both Node's
Argon2id and the RFC 9106 vector, so its output was discarded rather than
baked into a test.
