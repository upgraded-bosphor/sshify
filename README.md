# sshify

One command to connect to your remote machines. Persistent sessions that survive anything.

**sshify** wires together [Tailscale](https://tailscale.com) + SSH + [tmux](https://github.com/tmux/tmux) + [fzf](https://github.com/junegunn/fzf) into a seamless remote development workflow. No more remembering IPs, no more lost sessions, no more setup friction.

```
$ sshify

  Mac Studio — tmux sessions
  ▶ claude1  ● attached
    dev      ○ detached
    server   ○ detached
    + New session
```

## Requirements

**Local machine (the one you work from):**
- macOS (Apple Silicon or Intel)
- [Tailscale](https://tailscale.com) installed and running
- [Homebrew](https://brew.sh)
- Any modern terminal (iTerm2, Terminal.app, etc.)
- VS Code (optional, for remote editing)

**Remote machine (the one you connect to):**
- macOS (Linux support planned)
- Tailscale installed and running
- SSH enabled (System Settings > General > Sharing > Remote Login)
- Homebrew installed

## Quick Start

```bash
# Clone the repo
git clone https://github.com/upgraded-bosphor/sshify.git
cd sshify

# Run the interactive installer
./install.sh
```

The installer will walk you through:
1. Checking your environment
2. Installing fzf if needed
3. Picking a Tailscale peer to connect to
4. Setting up SSH keys
5. Installing tmux on the remote machine
6. Configuring everything

Once done, just type `sshify`.

## Usage

```bash
# Interactive session picker (default machine)
sshify

# Picker for a specific machine
sshify macstudio

# Connect directly to a session
sshify macstudio:claude1

# List all sessions on all machines
sshify ls

# Check machine status (online/offline, session count)
sshify status

# Show help
sshify help
```

## How It Works

```
┌─────────────┐      Tailscale       ┌──────────────┐
│  Your Mac    │◄────────────────────►│  Remote Mac  │
│              │    (WireGuard VPN)   │              │
│  sshify CLI  │                      │  tmux server │
│  fzf picker  │──── SSH tunnel ────►│  sessions... │
└─────────────┘                       └──────────────┘
```

1. **Tailscale** creates a secure WireGuard VPN between your machines. No port forwarding, no dynamic DNS, no firewall rules. It just works.

2. **SSH** connects through the Tailscale network using the stable Tailscale IP. Key-based auth means no passwords.

3. **tmux** on the remote machine keeps your terminal sessions alive. Close your laptop, lose your Wi-Fi, reboot — your sessions are still there.

4. **fzf** gives you a fast, interactive picker to choose which session to attach to or create a new one.

5. **sshify** ties it all together into a single command.

## Config

Configuration lives at `~/.config/sshify/config`:

```ini
[macstudio]
host=100.80.21.79
user=barathanaslan
alias=studio
default=true
```

Add more machines by adding sections:

```ini
[gaming-pc]
host=100.x.x.x
user=barathan
alias=gaming
default=false
```

## tmux Cheat Sheet

Once connected to a session:

| Keys | Action |
|------|--------|
| `Ctrl-b d` | Detach from session (it keeps running) |
| `Ctrl-b c` | Create a new window |
| `Ctrl-b n` | Next window |
| `Ctrl-b p` | Previous window |
| `Ctrl-b [` | Scroll mode (`q` to exit) |
| `Ctrl-b %` | Split pane vertically |
| `Ctrl-b "` | Split pane horizontally |
| `Ctrl-b x` | Kill current pane |
| `Ctrl-b ,` | Rename current window |

## VS Code Remote

The installer can optionally create a VS Code launcher app that opens VS Code connected to your remote machine via SSH. This uses the [Remote - SSH](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-ssh) extension.

## Troubleshooting

### "Full Disk Access" prompt on remote Mac

If you see keychain or file access issues on the remote machine, the SSH server (sshd) may need Full Disk Access:

1. On the remote Mac, open **System Settings > Privacy & Security > Full Disk Access**
2. Click the **+** button
3. Press `Cmd+Shift+G` and type `/usr/sbin/sshd-keygen-wrapper`
4. Add it and restart

### SSH connection timeout

- Make sure Tailscale is running on both machines (`tailscale status`)
- Check that Remote Login is enabled on the remote machine
- Try pinging the Tailscale IP: `ping <tailscale-ip>`

### tmux not found

sshify expects tmux at `/opt/homebrew/bin/tmux` (Homebrew on Apple Silicon). If tmux is installed elsewhere, the path will need to be adjusted.

### Keychain issues

The installer adds a keychain auto-unlock to the remote `.zshrc`. If you get keychain prompts, you may need to unlock it manually once:

```bash
security unlock-keychain ~/Library/Keychains/login.keychain-db
```

### Sessions not showing up

Make sure tmux is running on the remote machine:

```bash
ssh macstudio '/opt/homebrew/bin/tmux ls'
```

If this returns nothing, there are no active sessions. Use `sshify` and create a new one.

## Uninstall

```bash
./uninstall.sh
```

This removes:
- sshify config directory (`~/.config/sshify/`)
- sshify blocks from `~/.ssh/config`
- sshify blocks from remote `~/.zshrc`
- CLI symlink from `/usr/local/bin/`
- VS Code launcher app (if created)

It does **not** remove fzf, tmux, or SSH keys, as they may be used by other tools.

## License

MIT -- see [LICENSE](LICENSE).
