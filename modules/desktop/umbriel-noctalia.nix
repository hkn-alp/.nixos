{ config, pkgs, lib, inputs, ... }:
{
  # Flake Inputs
  imports = [
    inputs.noctalia.nixosModules.default
    inputs.noctalia-greeter.nixosModules.default
    inputs.umbriel.nixosModules.default
    inputs.luciole.nixosModules.default
  ];
  
  # --- Noctalia Shell ---
  programs.noctalia = {
    enable = true;
    systemd.enable = true;
    recommendedServices.enable = true;
  };

  # --- Noctalia Greeter ---
  services.displayManager.noctalia-greeter = {
    enable = true;
    passwordless-sync-users = [ "hakanalp" ];
  };

  # --- Umbriel Window Manager ---
  programs.umbriel.enable = true;

  # --- Luciole File Manager ---
  programs.luciole.enable = true;
  
  xdg.portal = {
    enable = true;
    extraPortals = [ config.programs.luciole.package ];
    config = {
      common."org.freedesktop.impl.portal.FileChooser" = lib.mkForce [ "luciole" ];
      umbriel."org.freedesktop.impl.portal.FileChooser" = lib.mkForce [ "luciole" ];
    };
  };

  # Force Software Rendering and Qt Theme Engine Runtime Variables
  environment.variables = {
    WLR_RENDERER_ALLOW_SOFTWARE = "1";
  };

  # Keyring
  services.gnome.gnome-keyring.enable = true;

  # System Packages
  environment.systemPackages = with pkgs; [
    wl-clipboard
    xwayland-satellite
    seahorse
    playerctl
  ];
}
