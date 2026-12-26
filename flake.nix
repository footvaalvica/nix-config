{
  description = "A simple NixOS flake";

  inputs = {
    # NixOS official package source
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    nixpkgs-master.url = "github:NixOS/nixpkgs/master";

    # Use `github:nix-darwin/nix-darwin/nix-darwin-26.05` to use Nixpkgs 26.05.
    nix-darwin.url = "github:nix-darwin/nix-darwin/master";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs-unstable";

    # Home manager
    home-manager.url = "github:nix-community/home-manager/master";
    home-manager.inputs.nixpkgs.follows = "nixpkgs-unstable";

    # Website
    website = {
      url = "github:footvaalvica/footvaalvica.com/gh-pages";
      flake = false;
    };

    openchamber = {
      url = "github:openchamber/openchamber";
      flake = false;
    };

    nix-homebrew.url = "github:zhaofengli/nix-homebrew";

    agenix.url = "github:ryantm/agenix";
    # Keep upstream's package inputs; KitchenOwl requires a recent Flutter.
    kitchenowl.url = "git+https://code.martials.no/Personal/kitchenowl-flake?ref=main";
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
    tjsousa-tap = {
      url = "github:tjsousa/homebrew-tap";
      flake = false;
    };
    sable-client = {
      url = "github:SableClient/homebrew-sable";
      flake = false;
    };
    oteurk-sidebar = {
      url = "github:otuerk/homebrew-sidebar";
      flake = false;
    };
    nuvio-tap = {
      url = "github:kadirmetin/homebrew-nuvio";
      flake = false;
    };

    deploy-rs.url = "github:serokell/deploy-rs";

    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
  };

  outputs = {
    self,
    nixpkgs,
    nixpkgs-unstable,
    home-manager,
    nix-darwin,
    nix-homebrew,
    homebrew-core,
    homebrew-cask,
    tjsousa-tap,
    sable-client,
    oteurk-sidebar,
    nur,
    website,
    deploy-rs,
    agenix,
    nixos-hardware,
    ...
  } @ inputs: let
    inherit (self) outputs;
    # Supported systems for your flake packages, shell, etc.
    systems = [
      "aarch64-linux"
      "i686-linux"
      "x86_64-linux"
      "aarch64-darwin"
      "x86_64-darwin"
    ];
    # This is a function that generates an attribute by calling a function you
    # pass to it, with each system as an argument
    forAllSystems = nixpkgs.lib.genAttrs systems;
    secrets = builtins.fromJSON (builtins.readFile "${self}/secrets/secrets.json");
    omiHomeManager = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs-unstable.legacyPackages.x86_64-linux;
      extraSpecialArgs = {inherit inputs outputs self;};
      modules = [
        ./home-manager/hosts/omi.nix
      ];
    };
    tojoHomeManager = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs-unstable.legacyPackages.x86_64-linux;
      extraSpecialArgs = {inherit inputs outputs self;};
      modules = [
        ./home-manager/hosts/tojo.nix
      ];
    };
  in {
    # Your custom packages
    # Accessible through 'nix build', 'nix shell', etc
    packages = forAllSystems (system: import ./pkgs nixpkgs.legacyPackages.${system});
    # Formatter for your nix files, available through 'nix fmt'
    # Other options beside 'alejandra' include 'nixpkgs-fmt'
    formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.alejandra);

    # Your custom packages and modifications, exported as overlays
    overlays = import ./overlays {inherit inputs;};
    # Reusable nixos modules you might want to export
    # These are usually stuff you would upstream into nixpkgs
    # TODO this line below should be used, the current solution sucks
    # # nixosModules = import ./modules/nixos;
    # Reusable home-manager modules you might want to export
    # These are usually stuff you would upstream into home-manager
    homeManagerModules = import ./home-manager/modules;

    nixosConfigurations = {
      omi = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = {inherit inputs outputs secrets;};
        modules = [
          nur.modules.nixos.default
          agenix.nixosModules.default
          nixos-hardware.nixosModules.intel-nuc-8i7beh
          (import ./modules/home-manager-unstable.nix {
            activationPackage = omiHomeManager.activationPackage;
          })
          # Import the previous configuration.nix we used,
          # so the old configuration file still takes effect
          ./hosts/omi/configuration.nix
        ];
      };
      tojo = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = {inherit inputs outputs secrets;};
        modules = [
          nur.modules.nixos.default
          agenix.nixosModules.default
          (import ./modules/home-manager-unstable.nix {
            activationPackage = tojoHomeManager.activationPackage;
          })

          # Import the previous configuration.nix we used,
          # so the old configuration file still takes effect
          ./hosts/tojo/configuration.nix
        ];
      };
    };

    deploy = {
      nodes = {
        omi = {
          hostname = "omi";
          profiles.system = {
            user = "root";
            sshUser = "root";
            path = deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations.omi;
          };
        };
        tojo = {
          hostname = "tojo";
          profiles.system = {
            user = "root";
            sshUser = "root";
            path = deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations.tojo;
          };
        };
      };
    };

    darwinConfigurations."sonic" = nix-darwin.lib.darwinSystem {
      system = "aarch64-darwin";
      specialArgs = {inherit inputs outputs secrets;};

      modules = [
        ./hosts/sonic/sonic.nix
        nix-homebrew.darwinModules.nix-homebrew
        home-manager.darwinModules.home-manager
        {
          home-manager.extraSpecialArgs = {inherit inputs;}; # <-- this is the key one
        }
      ];
    };

    darwinConfigurations."cloud" = nix-darwin.lib.darwinSystem {
      system = "aarch64-darwin";
      specialArgs = {inherit inputs outputs secrets;};

      modules = [
        ./hosts/cloud/configuration.nix
        nix-homebrew.darwinModules.nix-homebrew
        home-manager.darwinModules.home-manager
        {
          home-manager.extraSpecialArgs = {inherit inputs;}; # <-- this is the key one
        }
      ];
    };

    checks = builtins.mapAttrs (system: deployLib: deployLib.deployChecks self.deploy) deploy-rs.lib;
    # Standalone home-manager configuration entrypoint
    # Available through 'home-manager --flake .#your-username@your-hostname'
    homeConfigurations = {
      "deck@kiryu" = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs-unstable.legacyPackages.x86_64-linux; # Home-manager requires 'pkgs' instance
        extraSpecialArgs = {inherit inputs outputs self;};
        modules = [
          ./home-manager/hosts/kiryu.nix
        ];
      };
      "deck@joker" = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs-unstable.legacyPackages.x86_64-linux; # Home-manager requires 'pkgs' instance
        extraSpecialArgs = {inherit inputs outputs;};
        modules = [
          ./home-manager/hosts/joker.nix
        ];
      };
      "mateusp@omi" = omiHomeManager;
      "mateusp@tojo" = tojoHomeManager;
    };
  };
}
