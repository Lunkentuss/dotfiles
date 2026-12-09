{
  description = "Lunkentuss user environment";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs_unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs_22_05.url = "github:NixOS/nixpkgs/nixos-22.05";
    home-manager.url = "github:nix-community/home-manager/release-26.11";
    stylix.url = "github:danth/stylix/release-26.11";
    nixvim.url = "github:nix-community/nixvim/nixos-26.11";
    nixos-hardware.url = "github:NixOs/nixos-hardware";
    nixos-generators = {
      url = "github:nix-community/nixos-generators";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = inputs@{ self, nixpkgs, nixpkgs_unstable, nixpkgs_22_05
    , home-manager, stylix, nixvim, nixos-hardware, nixos-generators
    , flake-utils }:
    let
      allPackages = (system:
        with import nixpkgs { inherit system; };
        let
          pkgs_22_05 = import nixpkgs_22_05 { inherit system; };
          pkgs_unstable = import nixpkgs_unstable { inherit system; };
        in import nix/default.nix {
          inherit system pkgs;
          override_pkgs = {
            unstable = pkgs_unstable;
            "22_05" = pkgs_22_05;
          };
        });
    in flake-utils.lib.eachDefaultSystem (system:
      with import nixpkgs { inherit system; }; {
        defaultPackage = buildPackages.buildEnv {
          name = "lunkentuss-user-environment";
          paths = allPackages system;
        };
      }) // (let
        simplifyNixosConfigurations = nixpkgs.lib.concatMapAttrs
          (hostname: config: {
            ${hostname} = nixpkgs.lib.nixosSystem (config // {
              modules = config.modules ++ [ (import ./custom-config.nix).module ];
              specialArgs = {
                inherit inputs stylix nixvim hostname;
                system = config.system;
                packages = allPackages config.system;
                rootDir = ./.;
                customConfig = import ./custom-config.nix;
                isMacOsGuest = config.specialArgs.isMacOsGuest or false;
              };
            });
          });
        nixosConfigurations = simplifyNixosConfigurations {
          "nixos-rp4" = {
            system = "aarch64-linux";
            modules = [
              ./nixos/hardware/rp4/configuration.nix
              ./nixos/modules/rp4/configuration.nix
            ];
          };
          # Used to build the installer image for rp4
          "nixos-rp4-image" = {
            system = "aarch64-linux";
            modules = [
             "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix"
              ./nixos/modules/rp4/configuration.nix
            ];
          };
          "nixos-dell-xps" = {
            system = "x86_64-linux";
            modules = [
              ./nixos/hardware/dell-xps-15-9520/configuration.nix
              nixos-hardware.nixosModules.dell-xps-15-9520-nvidia
              ./nixos/modules/desktop/configuration.nix
              ./nixos/modules/virtualbox_host/configuration.nix
              (_: { hardware.nvidia.powerManagement.enable = true; })
              # Needed since 26.11, which bumped to 600. Can be removed in a couple of days once fix
              # is backported into 26.11.
              ({ config, ... }: { hardware.nvidia.package = config.boot.kernelPackages.nvidiaPackages.legacy_580; })
            ];
          };
          "nixos-work-vm" = {
            system = "x86_64-linux";
            modules = [
              ./nixos/hardware/virt-manager/configuration.nix
              ./nixos/modules/desktop/configuration.nix
              ./nixos/modules/qemu_guest/configuration.nix
              "${nixpkgs}/nixos/modules/profiles/qemu-guest.nix"
            ];
          };
          "vm-virtualbox-tmp" = {
            system = "x86_64-linux";
            modules = [
              ./nixos/hardware/virtualbox/configuration.nix
              ./nixos/modules/desktop/configuration.nix
              ./nixos/modules/virtualbox_guest/configuration.nix
            ];
          };
          "nixos-macbook-qemu" = {
            system = "aarch64-linux";
            modules = [
              ./nixos/hardware/qemu-macbook/configuration.nix
              ./nixos/modules/desktop/configuration.nix
            ];
            specialArgs = {
              isMacOsGuest = true;
            };
          };
          "nixos-desktop-vm" = {
            system = "x86_64-linux";
            modules = [
              ./nixos/modules/desktop/configuration.nix
              ./nixos/modules/virtualbox_guest/configuration.nix
              nixos-generators.nixosModules.all-formats
            ];
          };
          "live-iso" = {
            system = "x86_64-linux";
            modules = [
              "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
              ./nixos/modules/live-iso/configuration.nix
            ];
          };
        };
      in {
        inherit nixosConfigurations;
        image.rp4 = nixosConfigurations.nixos-rp4.config.system.build.sdImage;
      });
}
