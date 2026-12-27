# Security

If you find a security problem, please don't open a public issue. Go to **Security › Report a vulnerability** on this repo's page, only
I can see what you send there. Tell me the version, your system and how to make it happen. Don't send me your real notes, keys or
tokens, made-up ones are fine.

I make this alone in my free time, so it can take me a few days to answer. Only the newest version gets fixes.

I most want to hear about these:

- A Git repo or a note that can read or write files outside the vault
- A note, canvas, PDF or theme that can run code
- Notes, keys or tokens going somewhere they shouldn't
- Encrypted notes you can read without the key
- A way past the vault lock
- An update that installs something I didn't sign

Some things you should know before you trust the app with something important:

- Git sync uses a Dart library plus my own code, and it doesn't run the real `git`. No security expert has checked it.
- Encryption uses the same format as git-crypt. File names, sizes and dates can still be seen, and PDFs in a Git vault aren't
  encrypted at all. [ENCRYPTION.md](docs/formats/ENCRYPTION.md) has the details.
- The vault lock only stops people from opening the vault in the app. The files themselves aren't encrypted by it.
- The computer versions don't run in a sandbox. The terminal needs that, and so do vaults in any folder.
