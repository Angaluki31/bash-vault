# bash-vault

A small encrypted password manager written in Bash, using OpenSSL (AES-256 with PBKDF2 key derivation). Built as a learning project.

> **Not a replacement for a real password manager.** Use Bitwarden, KeePassXC or similar for your real accounts.

## Usage

```bash
bash vault.sh init                      # create a vault and set a master password
bash vault.sh add github mylogin        # add a login (leave the password empty to generate one)
bash vault.sh get github                # copy the password to the clipboard (cleared after 15s)
bash vault.sh get github -s             # show the password instead
bash vault.sh list
bash vault.sh rm github
bash vault.sh gen 24                    # generate a random password
bash vault.sh change-master
```

## How it works

- Data is encrypted with `openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt`
- The master password is read silently  and passed to OpenSSL through an environment variable, never as a command-line argument
- The vault is decrypted into memory only; no plaintext file is written to disk
- Saves are atomic (write to a temp file, then move it into place)
- A header check detects wrong master passwords

## Limitations 

- AES-CBC is not authenticated, so the vault does not detect deliberate tampering
- The master password cannot be recovered if forgotten
- Passwords exist in shell memory while the script runs
- The clipboard clear after 15 seconds wipes whatever is on the clipboard at that time

## Where data is stored

`~/.vault.enc`. Set `VAULT_FILE` to use another location.

## Requirements

Bash and OpenSSL (both included with Git Bash on Windows)