{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.ra;

  defaultRa = (import ../default.nix {
    inherit pkgs;
    withHorus = cfg.enableHorusOverlay;
  }).packages.ra;
in
{
  options.programs.ra = {
    enable = lib.mkEnableOption "Ra Steam launch wrapper for Linux";

    enableHorusOverlay = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Install the optional experimental Horus Vulkan HUD overlay (requires RA_ENABLE_HORUS_PROTOTYPE=1 at runtime)";
    };

    ref = lib.mkOption {
      type = lib.types.str;
      default = "main";
      description = "Git branch, tag, or commit reference for the DiogoAlbq/Ra repository";
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = defaultRa;
      defaultText = lib.literalExpression "(import ../default.nix { inherit pkgs; withHorus = config.programs.ra.enableHorusOverlay; }).packages.ra";
      description = "The Ra package to install";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    # Initialize ~/.config/ra/ra.conf from the example config only if missing
    system.userActivationScripts.raInitConfig = {
      text = ''
        if [ -n "''${HOME:-}" ] && [ ! -f "$HOME/.config/ra/ra.conf" ]; then
          mkdir -p "$HOME/.config/ra"
          cp "${cfg.package}/share/ra/ra.conf.example" "$HOME/.config/ra/ra.conf"
          chmod 644 "$HOME/.config/ra/ra.conf"
        fi
      '';
    };
  };
}
