{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  openssl,
  vulkan-loader,
  wayland,
  libxcb,
  libxkbcommon,
  bash,
  coreutils,
  gawk,
  gnugrep,
  gnused,
  makeWrapper,
}:

rustPlatform.buildRustPackage rec {
  pname = "ra";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "DiogoAlbq";
    repo = "Ra";
    rev = "v${version}";
    hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
  };

  cargoLock = {
    lockFile = ./Cargo.lock;
  };

  nativeBuildInputs = [
    pkg-config
    makeWrapper
  ];

  buildInputs = [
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

  postInstall = ''
    install -Dm755 bin/ra $out/bin/ra
    install -Dm755 bin/helios $out/bin/helios

    for tool in thoth maat khepri horus ptah hathor wadjet khnum seshat sopdu shu; do
      if [ -f "bin/$tool" ]; then
        install -Dm755 "bin/$tool" "$out/bin/$tool"
      fi
    done

    wrapProgram $out/bin/ra \
      --prefix PATH : ${lib.makeBinPath [ bash coreutils gawk gnugrep gnused ]}

    install -Dm644 ra.conf.example $out/share/ra/ra.conf.example
  '';

  meta = {
    description = "Steam launch wrapper and telemetry/tuning suite for NVIDIA GPUs on Linux";
    longDescription = ''
      Ra is a Steam launch wrapper and GPU tuning/telemetry suite for Linux,
      supporting NVIDIA, AMD, and Intel GPUs with profile composition,
      Gamescope integration, and optional Vulkan HUD overlay.
    '';
    homepage = "https://github.com/DiogoAlbq/Ra";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = "ra";
    maintainers = [ ];
  };
}
