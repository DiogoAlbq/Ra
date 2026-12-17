{
  description = "Ra - Steam launch wrapper for NVIDIA GPUs on Linux";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
    };
  };

  outputs = { self, nixpkgs, flake-utils, rust-overlay, ... }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        # Import nixpkgs with rust-overlay
        overlays = [ rust-overlay.overlays.default ];
        pkgs = import nixpkgs {
          inherit system overlays;
        };

        # Rust toolchain from rust-overlay via rust-toolchain.toml
        rustToolchain = pkgs.rust-bin.fromRustupToolchainFile ./rust-toolchain.toml;

        # Build the Rust workspace with buildRustPackage
        raRust = pkgs.rustPlatform.buildRustPackage rec {
          pname = "ra";
          version = "1.0.0";
          src = self;
          cargoLock = {
            lockFile = ./Cargo.lock;
          };
          nativeBuildInputs = [ pkgs.pkg-config ];
          buildInputs = with pkgs; [
            openssl
            vulkan-loader
            wayland
            libxcb
            libxkbcommon
          ];
          cargoFlags = [ "--workspace" "--exclude" "ra-dll" ];
          strictDeps = true;
        };

        # Build the Vulkan overlay separately (optional) using workspace Cargo.lock
        raHorusOverlay = pkgs.rustPlatform.buildRustPackage rec {
          pname = "ra-horus-overlay";
          version = "1.0.0";
          src = self;
          cargoLock = {
            lockFile = ./Cargo.lock;
          };
          nativeBuildInputs = [ pkgs.pkg-config ];
          buildInputs = with pkgs; [
            vulkan-headers
            vulkan-loader
            wayland
            libxcb
            libxkbcommon
          ];
          # Build only the overlay package
          cargoFlags = [ "--package" "ra-horus" ];
          strictDeps = true;
        };

        # Combined Rust binaries package
        raRustAll = pkgs.symlinkJoin {
          name = "ra-rust-all";
          paths = [ raRust raHorusOverlay ];
        };

        # Main package: bash wrapper + optional rust binaries
        ra = pkgs.stdenv.mkDerivation rec {
          pname = "ra";
          version = "1.0.0";
          src = self;
          nativeBuildInputs = with pkgs; [ bash coreutils gawk gnugrep gnused ];
          # nvidia-smi is part of NVIDIA driver, not a standalone package
          installPhase = ''
            mkdir -p $out/bin
            mkdir -p $out/share/vulkan/explicit_layer.d

            # Install main bash launcher
            cp bin/ra $out/bin/ra
            chmod +x $out/bin/ra

            # Install legacy helios binary for compatibility
            cp bin/helios $out/bin/helios
            chmod +x $out/bin/helios

            # Install deity tools (bash versions from bin/)
            for tool in thoth maat khepri horus ptah hathor wadjet khnum seshat sopdu shu; do
              if [ -f "bin/$tool" ]; then
                cp "bin/$tool" "$out/bin/$tool"
                chmod +x "$out/bin/$tool"
              fi
            done

            # Install Rust-built binaries if available
            if [ -d "${raRust}/bin" ]; then
              for tool in ra-rust thoth khepri seshat sopdu maat khnum ptah wadjet shu horus hathor; do
                if [ -f "${raRust}/bin/$tool" ]; then
                  cp "${raRust}/bin/$tool" "$out/bin/$tool"
                  chmod +x "$out/bin/$tool"
                fi
              done
            fi

            # Install Vulkan HUD layer if enabled
            if [ -f "${raHorusOverlay}/lib/libra_horus.so" ]; then
              cp "${raHorusOverlay}/lib/libra_horus.so" "$out/share/vulkan/explicit_layer.d/libra_horus.so"
              cp overlay/VK_LAYER_RA_horus.json "$out/share/vulkan/explicit_layer.d/VK_LAYER_RA_horus.json"
            fi

            # Install example config
            mkdir -p $out/share/ra
            cp ra.conf.example $out/share/ra/ra.conf.example
          '';
        };

        # NixOS module (per-system helper, re-exported at top-level)
        nixosModule = { config, pkgs, lib, ... }: {
          options = {
            programs.ra = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Enable Ra Steam launch wrapper for NVIDIA GPUs";
              };
              enableHorusOverlay = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Enable experimental Horus Vulkan HUD overlay (requires RA_ENABLE_HORUS_PROTOTYPE=1 at runtime)";
              };
            };
          };

          config = lib.mkIf config.programs.ra.enable {
            environment.systemPackages = [ ra ];
          };
        };

        # Home Manager module
        homeManagerModule = { config, pkgs, lib, ... }: {
          options = {
            programs.ra = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Enable Ra Steam launch wrapper for NVIDIA GPUs";
              };
              enableHorusOverlay = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Enable experimental Horus Vulkan HUD overlay";
              };
              steamLaunchOptions = lib.mkOption {
                type = lib.types.str;
                default = "ra -- %command%";
                description = "Default Steam launch options for games";
              };
            };
          };

          config = lib.mkIf config.programs.ra.enable {
            home.packages = [ ra ];

            home.sessionVariables = lib.mkIf config.programs.ra.enableHorusOverlay {
              VK_INSTANCE_LAYERS = "VK_LAYER_RA_horus";
            };

            xdg.configFile."ra/ra.conf" = {
              source = "${ra}/share/ra/ra.conf.example";
            };
          };
        };

      in {
        packages = {
          default = ra;
          ra = ra;
          ra-rust = raRust;
          ra-rust-all = raRustAll;
          ra-horus-overlay = raHorusOverlay;
        };

        devShells.default = pkgs.mkShell {
          buildInputs = with pkgs; [
            ra
            raRust
            rustToolchain
            cargo
            rust-analyzer
            bash-language-server
            pkgs.nixpkgs-fmt
            pkgs.nil
            pkgs.git
            pkgs.bashInteractive
          ];
          RUST_SRC_PATH = "${rustToolchain}/lib/rustlib/src/rust/library";
          shellHook = ''
            echo "Ra development shell"
            echo "Available: ra, ra-rust, thoth, khepri, seshat, sopdu, maat, khnum, ptah, wadjet, shu, horus, hathor"
          '';
        };

        checks = {
          fmt = pkgs.runCommandLocal "fmt-check" {
            src = pkgs.lib.cleanSourceWith { src = self; filter = path: type: path == "flake.nix" || pkgs.lib.hasSuffix ".nix" path; };
            nativeBuildInputs = [ pkgs.nixpkgs-fmt ];
          } ''
            nixpkgs-fmt --check $src
          '';
          build-all = ra;
          build-rust = raRust;
          build-overlay = raHorusOverlay;
        };

        # Per-system modules (kept for backward compatibility)
        nixosModules.default = nixosModule;
        homeManagerModules.default = homeManagerModule;
      }
    ) // {
      # Standard top-level NixOS & Home Manager modules (system-independent)
      nixosModules.default = { config, pkgs, lib, ... }:
        self.nixosModules.${pkgs.stdenv.hostPlatform.system}.default { inherit config pkgs lib; };

      homeManagerModules.default = { config, pkgs, lib, ... }:
        self.homeManagerModules.${pkgs.stdenv.hostPlatform.system}.default { inherit config pkgs lib; };

      overlays.default = final: prev: {
        ra = self.packages.${final.stdenv.hostPlatform.system}.ra;
        ra-rust = self.packages.${final.stdenv.hostPlatform.system}.ra-rust;
        ra-horus-overlay = self.packages.${final.stdenv.hostPlatform.system}.ra-horus-overlay;
      };
    };
}