{ pkgs, ... }: {
  environment.systemPackages = with pkgs; [
    signal-desktop
    joplin-desktop
    
    # Games
    (pkgs.gpuWrap supertuxkart)
    (pkgs.gpuWrap luanti)
  ];

  # --- Local File Transfer (LocalSend) ---
  programs.localsend = {
    enable = true;
    openFirewall = true;
  };
}
