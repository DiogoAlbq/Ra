{ pkgs ? import <nixpkgs> { }, rustToolchain ? "stable" }:

let
  # Rust toolchain from nixpkgs (or oxalica overlay if available)
  rust = pkgs."rust-bin-${rustToolchain}".latest.default;

  # Crane library (if available, otherwise fall back to buildRustPackage)
  craneLib = pkgs.makeRustPlatform {
    cargo = rust;
    rustc = rust;
  };

  # Build the Rust workspace with cargo
  raRust = pkgs.rustPlatform.buildRustPackage rec {
    pname = "ra";
    version = "0.1.0";
    src = ./.;
    cargoLock = {
      lockFile = ./Cargo.lock;
    };
    nativeBuildInputs = [ pkgs.pkg-config ];
    buildInputs = [
      pkgs.openssl
      pkgs.vulkan-loader
      pkgs.wayland
      pkgs.libxcb
      pkgs.libxkbcommon
    ];
    cargoFlags = [ "--workspace" "--exclude" "ra-dll" ];
    strictDeps = true;
  };

  # Build the Vulkan overlay separately (optional)
  raHorusOverlay = pkgs.rustPlatform.buildRustPackage rec {
    pname = "ra-horus-overlay";
    version = "0.1.0";
    src = ./overlay;
    cargoLock = {
      lockFile = ./overlay/Cargo.lock;
    };
    nativeBuildInputs = [ pkgs.pkg-config ];
    buildInputs = [
      pkgs.vulkan-headers
      pkgs.vulkan-loader
      pkgs.wayland
      pkgs.libxcb
      pkgs.libxkbcommon
    ];
    strictDeps = true;
  };

  # Main package: bash wrapper + optional rust binaries
  ra = pkgs.stdenv.mkDerivation rec {
    pname = "ra";
    version = "0.1.0";
    src = ./.;
    nativeBuildInputs = [ pkgs.bash pkgs.coreutils pkgs.gawk pkgs.gnugrep pkgs.gnused ];
    # nvidia-smi is part of the NVIDIA driver, not a standalone package
    installPhase = ''
      mkdir -p $out/bin
      mkdir -p $out/share/vulkan/explicit_layer.d

      # Install main bash launcher
      cp bin/ra $out/bin/ra
      chmod +x $out/bin/ra

      # Install Rust-built binary if available
      if [ -f "${raRust}/bin/ra-rust" ]; then
        cp "${raRust}/bin/ra-rust" "$out/bin/ra-rust"
        chmod +x "$out/bin/ra-rust"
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

in {
  packages = {
    default = ra;
    ra = ra;
    ra-rust = raRust;
    ra-horus-overlay = raHorusOverlay;
  };

  devShell = pkgs.mkShell {
    buildInputs = [
      ra
      raRust
      pkgs.cargo
      pkgs.rust-analyzer
      pkgs.bash-language-server
      pkgs.nixpkgs-fmt
    ];
    RUST_SRC_PATH = "${rust}/lib/rustlib/src/rust/library";
    shellHook = ''
      echo "Ra development shell (non-flake)"
      echo "Available: ra, ra-rust, thoth, khepri, seshat, sopdu, maat, khnum, ptah, wadjet, shu, horus, hathor"
    '';
  };
}