# Vault encryption

Encryption is a choice per vault and is off until you turn it on. Notes are encrypted in the format of
[git-crypt](https://github.com/AGWA/git-crypt), so the git-crypt tool on a computer opens a vault Note Duo encrypted, and
Note Duo opens a repository git-crypt encrypted.

The code is in `packages/git_crypt` (the cipher, the key file, the recovery phrase), `packages/sync` (git vaults),
`packages/vault` and `app/lib/services/local_encryption.dart` (local vaults).

## What it protects

| Vault | On your devices | On the server |
|---|---|---|
| Git | Files are readable in the vault's folder | Every file is encrypted except PDFs, `.gitattributes` and `.gitignore` |
| Local | Every file is encrypted in the vault's folder | There is none |

These stay visible to anyone who has the repository or the folder:

- the names of files and folders
- the size of each file
- the dates of files and commits
- the names of the devices, in the commits
- which files are identical, because the same text always gives the same bytes
- PDFs in a git vault
- in a git vault, every version from before encryption was turned on, unless you started a fresh history

Encryption doesn't protect against someone who can use your unlocked device.

The search index of an open vault holds the text of its notes and isn't encrypted. It is in the app's own folder on each device, never
in the vault.

Nobody can recover a lost key. Without the recovery phrase or the key file, and without a device that still has the key, the
notes are gone.

## An encrypted file

| Bytes | Content |
|---|---|
| 10 | `\0GITCRYPT\0` |
| 12 | the nonce: the first 12 bytes of HMAC-SHA1 of the plain file, made with the HMAC key |
| the rest | the file, encrypted with AES-256 in CTR mode |

A CTR block is the nonce, then a 32-bit big-endian counter that starts at 0. A file can be up to 64 GiB.

When a file is decrypted its HMAC is computed again and compared with the nonce. A changed file or a wrong key is refused.
Data that doesn't start with the header is returned as it is, as git-crypt does.

## The key

A key is a 32-byte AES key and a 64-byte HMAC key.

**The key file** is what `git-crypt export-key` writes. All numbers are 32-bit big-endian.

| Part | Content |
|---|---|
| Magic | `\0GITCRYPTKEY` |
| Version | 2 |
| Header fields | id, length, bytes. Id 1 is the key's name. Id 0 ends the header and has no length. |
| Entry fields | id 1 the key's version (0), id 3 the AES key, id 5 the HMAC key, id 0 the end |

A file with an unknown field is refused when the field's id is odd. Fields with an even id are skipped. A file of exactly
96 bytes without the magic is read as the two raw keys, the form from before git-crypt 0.4.

Only the default key works. Named keys (`git-crypt init -k name`) and keys shared through GPG don't. A repository that uses GPG
can be opened with the file `git-crypt export-key` makes.

**The recovery phrase** is 24 English words from BIP 39: a random 32-byte seed and its 8-bit checksum. The key comes from the
seed with HKDF-SHA256:

| | Salt | Info | Length |
|---|---|---|---|
| AES key | `noteduo-git-crypt-v1` | `aes` | 32 |
| HMAC key | `noteduo-git-crypt-v1` | `hmac` | 64 |

The result is a normal git-crypt key and can be exported as a key file. A key imported from a file has no phrase.

**The fingerprint** names a key without showing it. It is the first 8 bytes of SHA-256 of the AES key followed by the HMAC key, in
hex.

**Where the key is kept**: iCloud Keychain on Apple's systems, or this device's Keychain when iCloud Keychain isn't there. On the other
systems it is in their protected storage. It is never written into the vault.

## Git vaults

The files in the vault's folder are plain. They are encrypted as they go into git, so the server only gets encrypted ones.

Turning encryption on adds this at the end of the vault's `.gitattributes`. Lines that were there stay.

```
# Note Duo: encrypt the whole vault with git-crypt
* filter=git-crypt diff=git-crypt
.gitattributes !filter !diff
.gitignore !filter !diff
*.pdf !filter !diff
*.PDF !filter !diff
```

`.gitattributes` decides what is encrypted. When a file is read back, its first bytes decide if it needs decrypting.

PDFs are left out because an encrypted file changes completely at every save. Writing on a PDF would then upload all of it each
time. How a vault can keep them encrypted is in [PDF.md](PDF.md).

Turning it on asks what to do with the history:

- **Keep the history.** One commit stores every file encrypted. The versions before it stay readable on the server.
- **Start fresh.** The history is replaced by one encrypted commit with a force push. The old history stays on this device under
  `refs/noteduo/before-encryption-<date>`. Other devices have to download the vault again. A server may keep the old commits for
  a while.

Turning it off takes the git-crypt lines out of every `.gitattributes` and makes one commit with every file readable. Older versions
stay encrypted, and the key is kept to open them.

Commits in an encrypted vault don't name notes. They say `<device>: updated notes`.

Each device remembers that the vault is encrypted. If a change to `.gitattributes` from another device would store a note readable, the
sync stops before it commits. You choose to keep the vault encrypted, which mends `.gitattributes`, or to upload readable files from now on.

A device without the key downloads the repository but writes no files and commits nothing until it gets the key. It tries the
keys it has before it asks. `.git/noteduo/settings.json` keeps the fingerprint of the vault's key as `encryptionKey`.

To open the same vault on a computer, install git-crypt, export the key from Note Duo, then run
`git-crypt unlock <key file>` in the repository.

## Local vaults

Every file in the folder is encrypted, hidden ones and `.trash/` too. Obsidian and other apps can't read such a vault. PDFs are
encrypted as well.

One file stays plain, `.noteduo/encryption.json`:

```json
{
  "format" : "git-crypt",
  "keyFingerprint" : "0123456789abcdef",
  "state" : "on"
}
```

`state` is `on`, or `off` while the vault is being decrypted. The file is written before the first file is encrypted and
removed after the last one is decrypted. If the app stops halfway, the next time the vault opens it finishes. A vault that is half
converted still reads, because plain files are read as they are.

Each device remembers which key a vault uses, in the app's own folder. If `encryption.json` is gone, says `off` or names another key, the vault
doesn't open until you choose: keep its encryption, or take what the file says.

Files that other apps put in the folder are encrypted the next time the vault opens.

A vault in a folder picked from somewhere else can be opened with its key, but its encryption can't be turned on or off there.

An encrypted local vault that is connected to git is decrypted in its folder and becomes an encrypted git vault with the same
key.

## Locked iPhones and iPads

Files of an encrypted vault and its search index get iOS's `completeUnlessOpen` protection, so they can't be read while the device is
locked. `.git` is left out so that sync can finish. Picked folders are left out too, because other apps use them. Vaults that
aren't encrypted keep the system's default.
