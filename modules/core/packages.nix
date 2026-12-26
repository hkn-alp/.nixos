{ pkgs, ... }: {
  nixpkgs.config.allowUnfree = true;
  
  documentation.doc.enable = false;

  environment.systemPackages = with pkgs; [
    wget
    curl
    git
    unzip
    ripgrep
    pciutils
    usbutils
  ];
}
