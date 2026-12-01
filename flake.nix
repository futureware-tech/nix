{
  description = "Shared Nix settings (NixOS, Home Manager etc)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs";
    systems.url = "github:nix-systems/default";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      systems,
      git-hooks,
      ...
    }:
    let
      eachSystem = nixpkgs.lib.genAttrs (import systems);
    in
    {
      nixosModules = {
        # TODO: export single, default module and enable features using
        #       mkEnableOption in "fw.features" namespace.
        nix-settings = import ./modules/nix-settings.nix;
        nix-gc = import ./modules/nix-gc.nix;
        futureware = import ./modules/futureware.nix;
        tools = import ./modules/tools.nix;
        sshd = import ./modules/sshd.nix;
        git-safe-sync = import ./modules/git-safe-sync.nix;
        git-signing = import ./modules/git-signing.nix;
        nvidia = import ./modules/nvidia.nix;
        amd = import ./modules/amd.nix;
        stress = import ./modules/stress.nix;
        smart = import ./modules/smart.nix;
        systemd = import ./modules/systemd.nix;
        boot = import ./modules/boot.nix;
        chmod-mount = import ./modules/chmod-mount.nix;
        zfs = import ./modules/zfs.nix;
        tpm = import ./modules/tpm.nix;
        telegraf = import ./modules/telegraf.nix;
        identities = {
          _module.args.identities = import ./data/identities.nix;
        };
      };

      lib.pre-commit = import ./pre-commit.nix;

      homeModules.git-signing = import ./modules/git-signing-hm.nix;

      checks = eachSystem (system: {
        pre-commit-check = git-hooks.lib.${system}.run (
          self.lib.pre-commit
          // {
            src = ./.;
          }
        );
      });

      packages = eachSystem (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        {
          git-safe-sync = pkgs.callPackage ./packages/git-safe-sync.nix { };
        }
      );

      devShells = eachSystem (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
          inherit (self.checks.${system}.pre-commit-check) shellHook enabledPackages;
        in
        {
          default = pkgs.mkShell {
            packages = enabledPackages;
            inherit shellHook;
          };
        }
      );
    };
}
