{ pkgs, ... }: {
  # Dynamic Binary Execution
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [ stdenv.cc.cc.lib ] ++ (pkgs.appimageTools.defaultFhsEnvArgs.multiPkgs pkgs);
  };

  # DirEnv
  programs.direnv.enable = true;

  # Allow non-root access to USB-UART adapters, ST-Link/CMSIS-DAP probes, and logic analyzers
  services.udev.packages = with pkgs; [
    probe-rs-tools
    openocd
    sigrok-firmware-fx2lafw
  ];

  # Merge serial & debug-probe groups into your existing user definition
  users.users.hakanalp.extraGroups = [ "dialout" "plugdev" ];

  environment.systemPackages = with pkgs; [
    # --- GENERAL ---
    zed-editor-fhs # Zed Editor
    (gpuWrap freecad) # FreeCAD
    (gpuWrap paraview) # Paraview Visualizer
    texstudio # LaTeX IDE
    kicad # KiCad

    # --- HARDWARE DEV ---
    qemu # Full system emulation (includes qemu-system-riscv64 + GTK/SDL GUI)
    dtc # Device Tree Compiler (dtc) for .dts <-> .dtb
    ubootTools # mkimage / U-Boot image inspection
    renode # Virtual STM32G071 EC + I2C sensor/charger simulation
    probe-rs-tools # Modern Rust SWD flasher & RTT debugger (replaced old probe-rs pkg)
    openocd # Fallback SWD/JTAG programmer
    gcc-arm-embedded # ARM Cortex-M0+ cross-compiler for STM32 EC firmware
    sbomnix # Generates SPDX / CycloneDX SBOMs from Nix derivations (EU CRA)
    syft # Generates SBOMs from Debian/Ubuntu rootfs images (EU CRA)
    fwupd # Local LVFS capsule/firmware update testing
    picocom # Lightweight serial terminal for UART0 OpenSBI/U-Boot logs
    pulseview # GUI logic analyzer (sigrok) for I2C stylus & USB-C PD lines
    sigrok-cli # CLI protocol decoder

    # --- LANGUAGES ---
    # Language Servers
    nixd # nixd language server

    # Python & Jupyter
    (python3.withPackages (ps: with ps; [
      jupyterlab
      ipykernel
      numpy
      scipy
      matplotlib
      pandas
    ]))

    # Julia
    julia-bin

    # C/C++ Toolchain
    gcc
    clang
    gdb
    gnumake
    cmake

    # LaTeX
    texliveFull
  ];
}
