{ inputs, pkgs, ... }:

{
  nixpkgs.overlays = [
    (final: prev: {
      simpmusic = final.callPackage "${inputs.nixpkgs-simpmusic}/pkgs/by-name/si/simpmusic/package.nix" { };
    })
  ];

  environment.systemPackages = [ (pkgs.javaUiWrap pkgs.simpmusic) ];
}
