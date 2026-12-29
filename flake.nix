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

    # Temporary workarounds for upstream nixpkgs build failures live in
    # ./overlays, one overlay per file. Each file is a standard nixpkgs
    # overlay (a `final: prev: { ... }` function) and should carry a comment
    # naming the upstream report and the condition for removing it. To add a
    # workaround, drop a new .nix file into that directory; to remove one,
    # delete its file. The overlays are applied to both the Linux and macOS
    # targets.
    #
    # Load every regular .nix file in ./overlays in a stable (sorted) order.
    # Non-.nix files such as .keep are ignored, and an empty directory yields
    # no overlays. New files must be `git add`ed before the flake can see
    # them, because a flake only reads git-tracked paths.
    overlays = let
      entries = builtins.readDir ./overlays;
      names =
        builtins.filter
        (name: entries.${name} == "regular" && nixpkgs.lib.hasSuffix ".nix" name)
        (builtins.attrNames entries);
    in
      map (name: import ./overlays/${name}) (builtins.sort (a: b: a < b) names);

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
        # `.extend` layers the ./overlays workarounds onto that same package
        # set. home-manager re-imports nixpkgs from `pkgs.path` carrying
        # `pkgs.overlays`, and `.extend` appends to that list, so the
        # overrides survive the re-import. composeManyExtensions folds the
        # per-file overlays into one; an empty list is the identity overlay.
        pkgs = nixpkgs.legacyPackages.${arch}.extend (nixpkgs.lib.composeManyExtensions overlays);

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
      hermes = self.homeConfigurations.hermes.activationPackage;
      opencode = self.homeConfigurations.opencode.activationPackage;

      gpth-neo = nixpkgs.legacyPackages.x86_64-linux.callPackage ./bundles/utils/pkgs/gpth-neo/default.nix {};
      yamlresume = nixpkgs.legacyPackages.x86_64-linux.callPackage ./bundles/media-tools/pkgs/yamlresume/default.nix {};
    };

    # Build the macOS system and package on macOS. Linux-only activation
    # packages are deliberately excluded from the Darwin checks.
    #
    checks.aarch64-darwin = {
      macos = self.darwinConfigurations.macos.system;

      gpth-neo = nixpkgs.legacyPackages.aarch64-darwin.callPackage ./bundles/utils/pkgs/gpth-neo/default.nix {};
      yamlresume = nixpkgs.legacyPackages.aarch64-darwin.callPackage ./bundles/media-tools/pkgs/yamlresume/default.nix {};
    };

    # macOS configuration (nix-darwin + home-manager)
    #
    darwinConfigurations."macos" = nix-darwin.lib.darwinSystem {
      system = "aarch64-darwin";

      modules = [
        {
          nixpkgs.config.allowUnfree = true;
          nixpkgs.overlays = overlays;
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
      ];
      "hermes" = mkLinuxHomeConfig "x86_64-linux" "exedev" [
        ./bundles/hermes
        ./bundles/maple-proxy
      ];
      "opencode" = mkLinuxHomeConfig "x86_64-linux" "exedev" [
        ./bundles/hacking
        ./bundles/maple-proxy
        ./bundles/opencode
      ];
    };
  };
}
