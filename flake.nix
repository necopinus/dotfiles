{
  description = "Nix-managed dotfiles for macOS and exe.dev";

  # Input streams (flakes, not variables!)
  #
  inputs = {
    nixpkgs = {
      url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    };

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    self,
    nixpkgs,
    nix-darwin,
    home-manager,
    ...
  }: let
    # State versions for home-manager and nix-darwin as of 2025-11-23
    #
    # DO NOT UPDATE without first reading (and, if applicable, acting) on all
    # intervening release notes!
    #
    homeManagerStateVersion = "26.05";
    nixDarwinStateVersion = 7;

    # Common home-manager modules shared by every Linux target
    #
    linuxHomeManagerCommonModules = [
      {
        nixpkgs.config.allowUnfree = true;
        home.stateVersion = "${homeManagerStateVersion}";
      }

      ./systems/common
      ./systems/linux
    ];

    # Common home-manager modules shared by the macOS target
    #
    macosHomeManagerCommonModules = [
      # You would think you could parallel linuxHomeManagerCommonModules
      # here, but you would be wrong
      #
      #{
      #  nixpkgs.config.allowUnfree = true;
      #  home.stateVersion = "${homeManagerStateVersion}";
      #}

      ./systems/common
      ./systems/macos
    ];

    # Linux home-manager configuration factory. Takes the architecture
    # (e.g. "aarch64-linux"), the username, and any extra module imports
    # to layer on top of the common ones.
    #
    mkLinuxHomeConfig = arch: username: extra:
      home-manager.lib.homeManagerConfiguration {
        # Looks weird, but just let's home-manager re-use the existing NixPkgs
        # definition, which is more efficient. See:
        #
        #   https://discourse.nixos.org/t/two-ways-to-write-a-home-manager-flake-is-legacypackages-needed/28109
        #
        pkgs = nixpkgs.legacyPackages.${arch};

        modules =
          [
            {
              home.username = username;
              home.homeDirectory = "/home/${username}";
            }
          ]
          ++ extra
          ++ linuxHomeManagerCommonModules;
      };
  in {
    # Small, local checks for pre-push validation. The Darwin configuration is
    # evaluated by `nix flake check`, but is not built on Linux.
    #
    checks.x86_64-linux = {
      exedev = self.homeConfigurations.exedev.activationPackage;
      #gpth-neo = nixpkgs.legacyPackages.x86_64-linux.callPackage ./bundles/utils/pkgs/gpth-neo/default.nix {};
      hermes = self.homeConfigurations.hermes.activationPackage;
      yamlresume = nixpkgs.legacyPackages.x86_64-linux.callPackage ./bundles/media-tools/pkgs/yamlresume/default.nix {};
    };

    # Build the macOS system and package on macOS. Linux-only activation
    # packages are deliberately excluded from the Darwin checks.
    #
    checks.aarch64-darwin = {
      gpth-neo = nixpkgs.legacyPackages.aarch64-darwin.callPackage ./bundles/utils/pkgs/gpth-neo/default.nix {};
      macos = self.darwinConfigurations.macos.system;
      yamlresume = nixpkgs.legacyPackages.aarch64-darwin.callPackage ./bundles/media-tools/pkgs/yamlresume/default.nix {};
    };

    # macOS configuration (nix-darwin + home-manager)
    #
    darwinConfigurations."macos" = nix-darwin.lib.darwinSystem {
      system = "aarch64-darwin";

      modules = [
        {
          nixpkgs.config.allowUnfree = true;
          system.stateVersion = nixDarwinStateVersion;
          system.primaryUser = "necopinus";
          users.users.necopinus = {
            name = "necopinus";
            home = "/Users/necopinus";
          };
        }

        ./systems/macos/nix-darwin.nix

        home-manager.darwinModules.home-manager
        {
          home-manager = {
            useGlobalPkgs = true;
            useUserPackages = false;

            users.necopinus = {
              home.stateVersion = "${homeManagerStateVersion}";
              home.username = "necopinus";
              home.homeDirectory = "/Users/necopinus";

              imports = macosHomeManagerCommonModules;
            };
          };
        }
      ];
    };

    # Linux home-manager configurations (one per target).
    #
    homeConfigurations = {
      "exedev" = mkLinuxHomeConfig "x86_64-linux" "exedev" [
        ./bundles/hacking
        ./bundles/maple-proxy
        ./bundles/opencode
      ];
      "hermes" = mkLinuxHomeConfig "x86_64-linux" "exedev" [
        ./bundles/hermes
        ./bundles/maple-proxy
        ./bundles/opencode
      ];
    };
  };
}
