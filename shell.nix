{ pkgs ? import <nixpkgs> { } }:

let
  # Use the flake to get the devShell
  flake = builtins.getFlake (toString ./.) { };
  devShell = flake.devShells.${builtins.currentSystem}.default;
in devShell