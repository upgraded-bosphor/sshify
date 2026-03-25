# TailscaleTerminal v1 — Initial Release Plan

## Vision

A CLI tool that turns Tailscale + SSH + tmux into a seamless remote development workflow. One command to connect, persistent sessions that survive anything, interactive session picker, multi-machine support.

**Gap it fills:** Tailscale gives you the network. SSH gives you the shell. tmux gives you persistence. VS Code Remote gives you editing. Nothing wires them together into a frictionless workflow — this does.

## Name: `sshify`

GitHub: `upgraded-bosphor/sshify`
CLI command: `sshify`

## Architecture

```
tailscale-terminal/
├── README.md                  # Overview, demo GIF, quick start
├── LICENSE                    # MIT
├── install.sh                 # Interactive installer
├── uninstall.sh               # Clean removal
├── bin/
│   └── <toolname>             # Main CLI script (zsh)
├── lib/
│   ├── config.sh              # Config file read/write (~/.config/tailscale-terminal/)
│   ├── ssh.sh                 # SSH setup (config, keys)
│   ├── remote.sh              # Remote machine provisioning (tmux, zshrc mods)
│   ├── picker.sh              # fzf session picker
│   └── vscode.sh              # VS Code launcher app generation
├── config/
│   └── example.yaml           # Example config showing multi-machine setup
└── docs/
    ├── how-it-works.md        # Architecture explanation
    ├── troubleshooting.md     # Common issues (FDA, keychain, etc.)
    └── adding-machines.md     # How to add more remote machines
```

## Config File (~/.config/tailscale-terminal/config.yaml)

```yaml
machines:
  macstudio:
    host: 100.x.y.z           # Tailscale IP (auto-detected if possible)
    user: youruser
    alias: studio              # What you type to connect
    default: true              # Default machine if no args given

  gaming-pc:
    host: 100.x.x.x
    user: barathan
    alias: gaming
```

## CLI Interface

```bash
# Connect to default machine (interactive picker)
<toolname>

# Connect to specific machine
<toolname> macstudio

# Connect to specific session on specific machine
<toolname> macstudio:claude1

# List all sessions across all machines
<toolname> ls

# Add a new machine (interactive)
<toolname> add

# Remove a machine
<toolname> remove macstudio

# Status overview (which machines online, active sessions)
<toolname> status
```

## install.sh Flow

1. **Pre-flight checks**
   - macOS check (initially macOS-only, Linux later)
   - Tailscale installed and running
   - At least one peer visible in `tailscale status`

2. **Install dependencies (with confirmation)**
   - fzf (local, via Homebrew)
   - tmux (will be installed on remote machines during `add`)

3. **Interactive machine setup**
   - Show Tailscale peers, let user pick one
   - Test SSH connectivity
   - Set up SSH key auth if needed
   - Install tmux on remote
   - Configure remote .zshrc (prompt prefix, keychain unlock)
   - Set alias name

4. **Local setup**
   - Write config file
   - Add CLI to PATH (symlink to /usr/local/bin or add to .zshrc)
   - Optionally create VS Code launcher app

5. **Verify**
   - Test connection end-to-end
   - Show cheat sheet

## What Gets Modified on Remote Machine

Clearly documented and reversible:
- `~/.zshrc` — adds a clearly marked block (between `# --- tailscale-terminal BEGIN ---` and `# --- tailscale-terminal END ---`)
  - SSH prompt prefix showing machine name
  - Keychain auto-unlock (macOS only)
- tmux installed via Homebrew (if not present)

## What Gets Modified Locally

- `~/.ssh/config` — adds Host entries (clearly marked block)
- `~/.config/tailscale-terminal/` — config file
- `~/.zshrc` or `/usr/local/bin/` — CLI availability
- fzf installed via Homebrew (if not present)
- Optional: VS Code app in /Applications

## Implementation Phases

### Phase 1: Package Current Setup (THIS PR)
- [ ] `install.sh` — full interactive installer
- [ ] `uninstall.sh` — clean removal
- [ ] `bin/<toolname>` — main CLI with picker + direct connect
- [ ] `lib/` — modular shell functions
- [ ] `README.md` — clear docs with requirements
- [ ] Test on a clean setup

### Phase 2: Multi-Machine (next)
- [ ] Config file support
- [ ] `add`/`remove` subcommands
- [ ] Cross-machine session listing
- [ ] Machine selection in picker

### Phase 3: Polish
- [ ] ASCII art connection graphic in picker
- [ ] Demo GIF for README
- [ ] Eternal Terminal support as SSH alternative
- [ ] Linux support
- [ ] Homebrew formula (`brew install tailscale-terminal`)

## Requirements (for README)

**Local machine (the one you work from):**
- macOS (Apple Silicon or Intel)
- [Tailscale](https://tailscale.com) installed and running
- [Homebrew](https://brew.sh)
- iTerm2 or any modern terminal
- VS Code (optional, for remote editing)

**Remote machine (the one you connect to):**
- macOS (Linux support planned)
- Tailscale installed and running
- SSH enabled (Remote Login in System Settings)
- Homebrew installed

## Decisions Made

1. **Tool name**: `sshify`
2. **GitHub org**: `upgraded-bosphor`
3. **Shell**: zsh only for v1
4. **Config format**: simple key-value (no YAML parser needed)
5. **macOS only** for v1 — no Linux until there's a machine to test on
6. **Phase 1 only** for this PR — single machine, installer, clean docs
