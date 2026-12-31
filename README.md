# Dotfiles

Personal configuration files managed with [chezmoi](https://www.chezmoi.io/) and [KeePassXC](https://keepassxc.org/) (`keepassxc-cli`), designed to run inside my [`distrobox-dev`](https://github.com/PaulBarriere/distrobox-dev) container (on Fedora Silverblue + Distrobox or Windows 11 + Podman + Rex).

## Included Configuration

* **Shell (`zsh`)**: `zinit` (`zsh-syntax-highlighting`, `zsh-completions`, `zsh-autosuggestions`, `fzf-tab`), `starship`, `zoxide` (`j`), `fzf`, persistent `~/.zsh_history`, corporate CA variables (`NODE_EXTRA_CA_CERTS`, `UV_NATIVE_TLS`).
* **Editor (`nvim`)**: LazyVim + `ai.avante` (`gemini-cli` ACP), Python (`basedpyright`, `ruff`), Go, Angular, Terraform, Markdown, JSON, Prettier, `neogen`, `mini-surround`.
* **Git & Forges**: mandatory GPG commit signing (`commit.gpgsign = true`) with per-forge conditional configs (`si-devops-gitlab.edf.fr` via `glab`, `github.com` via `GH_TOKEN`/`GITHUB_PERSONAL_ACCESS_TOKEN`, `codeberg.org`), plus `lazygit`, `glab`, and `gh`.
* **npm (`.npmrc`)**: user-local global prefix (`~/.npm-global`) and corporate mirror configuration when `work_employer = "edf"`.

---

## Required KeePassXC Entries (`secrets.kdbx`)

All entries live at the root of the `.kdbx` database:

| Entry Title | Fields / Attachments | Description |
|---|---|---|
| `edf_glab_token` *(when `work_employer = "edf"`)* | `UserName` = EDF GitLab username (e.g. `PB0B14AL`)<br>`Password` = EDF GitLab Personal Access Token | Configures `~/.config/glab-cli/config.yml` and Git HTTPS auth on `si-devops-gitlab.edf.fr` |
| `thales_artemis_proxy_url` *(when `work_employer = "thales"`)* | `Password` = full proxy URL | Configures `~/.config/proxy.env` for Thales |
| `github_pat` | `Password` = GitHub Fine-grained PAT (*Contents*, *Pull requests*, *Issues*, *Workflows* R/W) | Exports `GITHUB_PERSONAL_ACCESS_TOKEN` & `GH_TOKEN` (`gh` CLI + Git HTTPS credential helper) |
| `codeberg_token` | `UserName`, `Password` | Configures `~/.config/git/.codeberg-credentials` |
| `gpg_signing_keys` | Attachments: `gpg_edf.asc`, `gpg_github.asc`, `gpg_codeberg.asc` | Armored private signing keys (`gpg --armor --export-secret-keys <email>`), imported and trusted automatically once per home by `run_once_after_import-gpg-keys.sh` |

---

## Installation on a New Machine

### 1. Create `~/.config/chezmoi/chezmoi.toml`

```sh
mkdir -p ~/.config/chezmoi
cat > ~/.config/chezmoi/chezmoi.toml <<'EOF'
[keepassxc]
    database = "~/keepass/secrets.kdbx"

[data]
    work_employer = "edf"
EOF
```

*(Set `work_employer = ""` on personal machines or `"thales"` if applicable.)*

### 2. Initialize & Apply

If you already have your `secrets.kdbx` file mounted at `~/keepass/secrets.kdbx`:

```sh
chezmoi init --apply https://github.com/PaulBarriere/dotfiles.git
```

### 3. Creating `secrets.kdbx` via CLI Only (No KeePassXC GUI Needed)

On a locked-down workstation without the KeePassXC desktop app, create the database and Ed25519 GPG keys directly inside the container with `keepassxc-cli` and `gpg`:

```sh
DB=~/keepass/secrets.kdbx
TMP=$(mktemp -d) && mkdir -p -m 700 "$TMP/gnupg"

# 1. Generate Ed25519 signing keys
for pair in \
  "Paul BARRIERE:paul-externe.barriere@edf.fr:gpg_edf" \
  "Paul BARRIERE:paulbarriere29@gmail.com:gpg_github" \
  "PaulBarriere:paulbarriere@noreply.codeberg.org:gpg_codeberg"; do
    NAME=${pair%%:*}; REST=${pair#*:}; EMAIL=${REST%%:*}; FILE=${REST##*:}
    GNUPGHOME="$TMP/gnupg" gpg --batch --pinentry-mode loopback --passphrase "" \
      --quick-generate-key "$NAME <$EMAIL>" ed25519 sign 0
    GNUPGHOME="$TMP/gnupg" gpg --armor --batch --pinentry-mode loopback --passphrase "" \
      --export-secret-keys "$EMAIL" > "$TMP/${FILE}.asc"
    GNUPGHOME="$TMP/gnupg" gpg --armor --export "$EMAIL" > ~/keepass/${FILE}_pub.asc
done

# 2. Create database and add entries (prompts interactively for passwords)
keepassxc-cli db-create -p "$DB"
keepassxc-cli add -u PB0B14AL -p "$DB" edf_glab_token
keepassxc-cli add -p "$DB" github_pat
keepassxc-cli add -u PaulBarriere -p "$DB" codeberg_token
keepassxc-cli add "$DB" gpg_signing_keys
keepassxc-cli attachment-import "$DB" gpg_signing_keys gpg_edf.asc "$TMP/gpg_edf.asc"
keepassxc-cli attachment-import "$DB" gpg_signing_keys gpg_github.asc "$TMP/gpg_github.asc"
keepassxc-cli attachment-import "$DB" gpg_signing_keys gpg_codeberg.asc "$TMP/gpg_codeberg.asc"
rm -rf "$TMP"

# 3. Apply dotfiles & register public GPG keys
chezmoi init --apply https://github.com/PaulBarriere/dotfiles.git
glab gpg-key add ~/keepass/gpg_edf_pub.asc
# Paste ~/keepass/gpg_github_pub.asc at https://github.com/settings/gpg/new
```
