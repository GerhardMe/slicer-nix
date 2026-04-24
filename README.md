# 3D Slicer for Nix

Run [3D Slicer](https://www.slicer.org/) on any Linux with Nix, including the [Raidionics](https://github.com/raidionics/Raidionics-Slicer) AI segmentation plugin.

Works on **any Linux distro with Nix installed** (NixOS, Ubuntu, Fedora, Arch, etc.).

## Quick Start

```bash
git clone https://github.com/YOUR_USER/slicer-nix
cd slicer-nix
nix run
```

## First Time Setup

### 1. Enable rootless containers (required for Raidionics AI)

**On NixOS:**
```nix
# Add to /etc/nixos/configuration.nix:
users.users.YOUR_USER = {
  subUidRanges = [{ startUid = 100000; count = 65536; }];
  subGidRanges = [{ startGid = 100000; count = 65536; }];
};
```
Then: `sudo nixos-rebuild switch`

**On other distros:**
Usually automatic. Check that `/etc/subuid` and `/etc/subgid` contain entries for your user.

### 2. Pull the Raidionics Docker image

```bash
nix develop
podman pull dbouget/raidionics-rads:v1.3-py39-cpu
```

### 3. Run Slicer

```bash
nix run   # Must run from this directory
```

## Updating Versions

Edit the version variables at the top of `flake.nix`:

```nix
slicerVersion = "5.10";
slicerRevision = "34045";
raidionicsVersion = "1.2.0";
```

Then rebuild:
```bash
nix build
```

To get the new hash after changing versions, run `nix build` - it will fail with the correct hash to use.

## Project Structure

```
├── flake.nix      # Downloads Slicer + Raidionics, sets up environment
├── flake.lock     # Locked nixpkgs version
├── .local/        # Runtime data (gitignored, created on first run)
└── .config/       # Container config (gitignored, created on first run)
```

Slicer and Raidionics are downloaded automatically by Nix - no binaries in this repo.

## Notes

- **Run from this directory** - config/data is stored locally in `.local/` and `.config/`
- **Extension Manager** is disabled (Nix store is read-only)
- **Raidionics data** is stored in `~/.raidionics-slicer/` (hardcoded by plugin)
- Uses **Podman** (rootless) for container support

## License

- 3D Slicer: BSD - https://www.slicer.org/
- Raidionics: BSD-2-Clause
- This packaging: MIT
