{
  pkgs ? import <nixpkgs> { },
  withHorus ? false,
}:

let
  # Runtime tools required by bin/ra (ensures functionality inside Steam runtime)
  runtimeDeps = with pkgs; [
    coreutils
    gawk
    gnugrep
    gnused
    findutils
    pciutils
  ];

  # Build the Rust workspace with standard nixpkgs rustPlatform
  raRust = pkgs.rustPlatform.buildRustPackage rec {
    pname = "ra";
    version = "0.1.0";
    src = ./.;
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
    cargoBuildFlags = [
      "--workspace"
      "--exclude"
      "ra-dll"
    ];
    strictDeps = true;
  };

  # Build the Vulkan overlay separately using the root workspace Cargo.lock
  raHorusOverlay = pkgs.rustPlatform.buildRustPackage rec {
    pname = "ra-horus-overlay";
    version = "0.1.0";
    src = ./.;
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
    cargoBuildFlags = [
      "--package"
      "ra-horus"
    ];
    strictDeps = true;
  };

  # Main package: bash wrapper + ra-rust binary (+ optional Horus Vulkan overlay)
  ra = pkgs.stdenv.mkDerivation rec {
    pname = "ra";
    version = "0.1.0";
    src = ./.;
    nativeBuildInputs = with pkgs; [
      makeWrapper
      bash
      coreutils
      gawk
      gnugrep
      gnused
    ];
    installPhase = ''
      mkdir -p $out/bin
      mkdir -p $out/share/ra

      # Install main bash launcher
      cp bin/ra $out/bin/ra
      chmod +x $out/bin/ra

      wrapProgram $out/bin/ra \
        --prefix PATH : ${pkgs.lib.makeBinPath runtimeDeps}

      # Install Rust-built binary if available
      if [ -f "${raRust}/bin/ra-rust" ]; then
        cp "${raRust}/bin/ra-rust" "$out/bin/ra-rust"
        chmod +x "$out/bin/ra-rust"
      fi

      # Install example config
      cp ra.conf.example $out/share/ra/ra.conf.example
    '' + pkgs.lib.optionalString withHorus ''
      # Install optional Horus Vulkan HUD layer
      if [ -f "${raHorusOverlay}/lib/libra_horus.so" ]; then
        mkdir -p $out/share/vulkan/explicit_layer.d
        cp "${raHorusOverlay}/lib/libra_horus.so" "$out/share/vulkan/explicit_layer.d/libra_horus.so"
        cp overlay/VK_LAYER_RA_horus.json "$out/share/vulkan/explicit_layer.d/VK_LAYER_RA_horus.json"
      fi
    '';
  };

in
{
  packages = {
    default = ra;
    ra = ra;
    ra-rust = raRust;
    ra-horus-overlay = raHorusOverlay;
  };

  devShell = pkgs.mkShell {
    buildInputs = with pkgs; [
      ra
      raRust
      cargo
      rustc
      rust-analyzer
      bash-language-server
      nixpkgs-fmt
    ];
    shellHook = ''
      echo "Ra development shell (non-flake)"
      echo "Available: ra, ra-rust"
    '';
  };
}
