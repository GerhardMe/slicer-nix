{
  description = "3D Slicer with Raidionics plugin for Nix";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };

      # ============================================================
      # VERSION CONFIGURATION - Update these to upgrade
      # ============================================================
      slicerVersion = "5.10";
      slicerRevision = "34045";
      raidionicsVersion = "1.2.0";
      raidionicsDockerImage = "dbouget/raidionics-rads:v1.3-py39-cpu";

      # ============================================================

      # Download 3D Slicer tarball
      slicerTarball = pkgs.fetchurl {
        url = "https://download.slicer.org/download?version=${slicerVersion}&os=linux&stability=release";
        hash = "sha256-aCEp2xZz3ToOvDUAXE8wfZ3T3BAdGf1/SEAxMIVPT/U=";
        name = "slicer-${slicerVersion}.tar.gz";
      };

      # Download Raidionics plugin from GitHub
      raidionicsSrc = pkgs.fetchFromGitHub {
        owner = "raidionics";
        repo = "Raidionics-Slicer";
        rev = "v${raidionicsVersion}";
        hash = "sha256-spV+XsT+TC3d/EIoCFljpvSOH2C0HkV5jxlfttA2/hY=";
      };

      slicerDrv = pkgs.stdenv.mkDerivation {
        name = "slicer-${slicerVersion}";
        src = raidionicsSrc;

        nativeBuildInputs = [ pkgs.autoPatchelfHook pkgs.gnutar pkgs.gzip ];
        autoPatchelfIgnoreMissingDeps = true;

        buildInputs = with pkgs; [
          stdenv.cc.cc.lib
          libxcb
          xcbutilwm
          xcbutilimage
          xcbutilkeysyms
          xcbutilrenderutil
          libX11
          libXrender
          libXext
          libXi
          libXt
          libXmu
          libXfixes
          libXcursor
          libXrandr
          libXinerama
          libXtst
          libSM
          libICE
          libGL
          libGLU
          libxkbcommon
          pcre2
          fontconfig
          freetype
          zlib
          glib
          dbus
          nspr
          nss
          cups
          expat
          libuuid
          libXcomposite
          libXdamage
          hwloc
          alsa-lib
          pulseaudio
          libxcrypt
        ];

        unpackPhase = ''
          # Extract Slicer
          mkdir -p slicer-extracted
          tar -xzf ${slicerTarball} -C slicer-extracted --strip-components=1

          # Copy Raidionics source
          cp -r $src raidionics
        '';

        installPhase = ''
          mkdir -p $out

          # Copy Slicer
          cp -r slicer-extracted/* $out/

          # Copy Raidionics plugin
          mkdir -p $out/Raidionics-Slicer
          cp -r raidionics/* $out/Raidionics-Slicer/

          # Create extensions directory
          mkdir -p $out/slicer.org/Extensions-${slicerRevision}
        '';
      };

    in
    {
      packages.${system}.default = pkgs.writeShellScriptBin "slicer" ''
        # Use current directory as project root (run from project dir)
        PROJECT_ROOT="$PWD"

        # Create local directories for container/slicer data
        mkdir -p "$PROJECT_ROOT/.local/bin"
        mkdir -p "$PROJECT_ROOT/.local/share/slicer.org/Extensions-${slicerRevision}"
        mkdir -p "$PROJECT_ROOT/.local/share/containers/storage"
        mkdir -p "$PROJECT_ROOT/.config/containers"

        # Create container config files if they don't exist
        [ -f "$PROJECT_ROOT/.config/containers/containers.conf" ] || cat > "$PROJECT_ROOT/.config/containers/containers.conf" <<'CONF'
[containers]
default_capabilities = ["CHOWN", "DAC_OVERRIDE", "FOWNER", "SETGID", "SETUID"]
CONF

        [ -f "$PROJECT_ROOT/.config/containers/registries.conf" ] || cat > "$PROJECT_ROOT/.config/containers/registries.conf" <<'CONF'
[registries.search]
registries = ["docker.io"]
CONF

        [ -f "$PROJECT_ROOT/.config/containers/policy.json" ] || cat > "$PROJECT_ROOT/.config/containers/policy.json" <<'CONF'
{"default": [{"type": "insecureAcceptAnything"}]}
CONF

        [ -f "$PROJECT_ROOT/.config/containers/storage.conf" ] || cat > "$PROJECT_ROOT/.config/containers/storage.conf" <<CONF
[storage]
driver = "overlay"
runroot = "$PROJECT_ROOT/.local/share/containers/runroot"
graphroot = "$PROJECT_ROOT/.local/share/containers/storage"
CONF

        # Create docker -> podman symlink for Raidionics (local to project)
        ln -sf "${pkgs.podman}/bin/podman" "$PROJECT_ROOT/.local/bin/docker"

        # Container configuration (all local to project)
        export CONTAINERS_CONF="$PROJECT_ROOT/.config/containers/containers.conf"
        export CONTAINERS_REGISTRIES_CONF="$PROJECT_ROOT/.config/containers/registries.conf"
        export CONTAINERS_STORAGE_CONF="$PROJECT_ROOT/.config/containers/storage.conf"

        # Graphics
        export LIBGL_DRIVERS_PATH="${pkgs.mesa}/lib/dri"
        export LD_LIBRARY_PATH="${pkgs.mesa}/lib:${slicerDrv}/lib:${slicerDrv}/lib/Slicer-${slicerVersion}:''${LD_LIBRARY_PATH:-}"

        # Slicer config (local to project)
        export XDG_DATA_HOME="$PROJECT_ROOT/.local/share"
        export SLICER_HOME="${slicerDrv}"
        export QTWEBENGINE_DISABLE_SANDBOX=1

        # Add local bin and podman to PATH
        export PATH="$PROJECT_ROOT/.local/bin:${pkgs.podman}/bin:${pkgs.slirp4netns}/bin:${pkgs.fuse-overlayfs}/bin:$PATH"

        echo ""
        echo "3D Slicer ${slicerVersion} + Raidionics ${raidionicsVersion}"
        echo "Docker path for Raidionics: $PROJECT_ROOT/.local/bin/docker"
        echo ""

        exec "${slicerDrv}/Slicer" \
          --additional-module-paths \
            "${slicerDrv}/Raidionics-Slicer/Raidionics" \
            "$PROJECT_ROOT/.local/share/slicer.org/Extensions-${slicerRevision}" \
          "$@"
      '';

      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          podman
          podman-compose
          slirp4netns
          fuse-overlayfs
        ];
        shellHook = ''
          alias docker=podman
          export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
          export DOCKER_HOST="unix://$XDG_RUNTIME_DIR/podman/podman.sock"

          # All container config is local to this project
          mkdir -p .config/containers .local/share/containers/storage .local/bin

          [ -f .config/containers/containers.conf ] || cat > .config/containers/containers.conf <<'EOF'
[containers]
default_capabilities = ["CHOWN", "DAC_OVERRIDE", "FOWNER", "SETGID", "SETUID"]
EOF

          [ -f .config/containers/registries.conf ] || cat > .config/containers/registries.conf <<'EOF'
[registries.search]
registries = ["docker.io"]
EOF

          [ -f .config/containers/policy.json ] || cat > .config/containers/policy.json <<'EOF'
{"default": [{"type": "insecureAcceptAnything"}]}
EOF

          [ -f .config/containers/storage.conf ] || cat > .config/containers/storage.conf <<EOF
[storage]
driver = "overlay"
runroot = "$PWD/.local/share/containers/runroot"
graphroot = "$PWD/.local/share/containers/storage"
EOF

          export CONTAINERS_CONF="$PWD/.config/containers/containers.conf"
          export CONTAINERS_REGISTRIES_CONF="$PWD/.config/containers/registries.conf"
          export CONTAINERS_STORAGE_CONF="$PWD/.config/containers/storage.conf"

          # Local docker symlink
          ln -sf "${pkgs.podman}/bin/podman" "$PWD/.local/bin/docker"
          export PATH="$PWD/.local/bin:$PATH"

          cat <<EOF

  3D Slicer ${slicerVersion} + Raidionics ${raidionicsVersion}
  ════════════════════════════════════════════════════════════

  Works on any Linux with Nix installed.

  FIRST TIME SETUP:

    1. Enable rootless containers:
       • NixOS: add to configuration.nix:
           users.users.YOUR_USER = {
             subUidRanges = [{ startUid=100000; count=65536; }];
             subGidRanges = [{ startGid=100000; count=65536; }];
           };
         Then: sudo nixos-rebuild switch
       • Other distros: usually automatic (check /etc/subuid)

    2. Download Raidionics AI Docker image (~2GB):
         podman pull ${raidionicsDockerImage}

  COMMANDS:
    nix run       Launch 3D Slicer (run from this directory)
    podman        Container commands (stored locally in .local/)

EOF
        '';
      };
    };
}
