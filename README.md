# Cursor config

Hardened configuration for the CLI on Ubuntu. It installs the config only. Install `grok` yourself first.

## Limits

The hooks are a tripwire, not a security boundary. The sandbox and approvals are the real protection.

Importantly, one of the key to hardening is that we use **bwrap**. It runs each agent command inside its own Linux namespaces (no root needed), and its own filesystem version. grok uses this to hide the paths in the `sandbox.toml` deny list (~/.ssh, ~/.aws, .env, keys) by mounting empty placeholders over them. 

Without `bubblewrap`, those deny rules aren't enforced on Linux, so this setup requires it.

## Requirements

- Ubuntu (24.04 or later recommended)

## Install

```bash
git clone https://github.com/simcap/cursorconfig.git
cd cursorconfig
./install.sh            # or: ./install.sh --lock
```

Unless, it is a company wide install, start `grok`, run `/privacy` and choose **Opt out**. 

Existing files are backed up as `*.bak-<timestamp>`. If you had a `~/.grok/config.toml`, copy your personal settings (for example `[models]`) back from the backup.

As we ar sandbox, for each new project do:

```
> cd my-project
> grok --trust    # as we are sandboxed do that before
> grok 
```

## What it installs

| File | Effect |
|---|---|
| `~/.grok/config.toml` | Auto permission mode, no remembered approvals, `strict-dev` sandbox, gitignored files hidden, telemetry and trace upload off, deny rules for dangerous commands and secret files |
| `~/.grok/sandbox.toml` | `strict-dev` profile: workspace-only writes, no network for commands, credential folders and `.env`/key files unreadable |
| `~/.grok/hooks/guard.json` + `scripts/` | Checks each shell command and file read; blocks sudo, `curl \| sh`, force-push, publishing, git config changes, and access to keys and `.env` files. Blocks the action if the check fails. |
| `/etc/grok/requirements.toml` (`--lock` only) | Root-owned. Prevents switching to always-approve (`--yolo`, `/always-approve`, Ctrl+O) |

## When something is blocked

- **A command needs the network** (e.g. `npm install`): run that session with `grok --sandbox workspace`.
- **A guard rule is wrong for you**: edit the `check` line in `~/.grok/hooks/scripts/guard-shell.sh`. Test it with:
  ```bash
  jq -cn '{toolInput:{command:"your command"}}' | ~/.grok/hooks/scripts/guard-shell.sh; echo $?   # 0 = allowed, 2 = blocked
  ```
- **Check what grok loaded**: `grok inspect`.


## Uninstall

```bash
rm -r ~/.grok/hooks/guard.json ~/.grok/hooks/scripts ~/.grok/sandbox.toml ~/.grok/config.toml
sudo rm -f /etc/grok/requirements.toml
```

Then restore any `~/.grok/*.bak-<timestamp>` file you want to keep.
