{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs";
    flake-parts.url = "github:hercules-ci/flake-parts";
    flake-root.url = "github:srid/flake-root";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    gomod2nix.url = "github:nix-community/gomod2nix";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    systems.url = "github:nix-systems/default";
  };

  outputs =
    inputs@{ flake-parts, systems, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } (
      top@{
        config,
        withSystem,
        moduleWithSystem,
        ...
      }:
      {
        imports = [
          inputs.git-hooks.flakeModule
          inputs.flake-root.flakeModule
          inputs.treefmt-nix.flakeModule
        ];
        systems = import systems;
        perSystem =
          {
            config,
            self',
            inputs',
            system,
            pkgs,
            ...
          }:
          let
            pkgs = import inputs.nixpkgs {
              inherit system;
              overlays = [
                inputs.gomod2nix.overlays.default
                (final: prev: { })
              ];
              config = { };
            };
            version = inputs.self.shortRev or "development";
          in
          {
            # Per-system attributes can be defined here. The self' and inputs'
            # module parameters provide easy access to attributes of the same
            # system.
            packages =
              let
                dockerfmt = pkgs.buildGoApplication {
                  inherit version;
                  pname = "gron";
                  modules = ./gomod2nix.toml;
                  src = ./.;
                  meta = with pkgs.lib; {
                    main = "dockerfmt";
                    description = "Dockerfile formatter";
                    homepage = "https://github.com/reteps/dockerfmt";
                    license = licenses.mit;
                    maintainers = with maintainers; [ lafrenierejm ];
                  };
                };
              in
              {
                inherit dockerfmt;
                default = dockerfmt;
              };

            # Auto formatters.
            treefmt.config = {
              projectRootFile = ".git/config";
              flakeCheck = false; # use check from git-hooks
              programs = {
                gofumpt.enable = true;
                nixfmt.enable = true;
              };
            };

            pre-commit = {
              check.enable = true;
              settings.hooks = {
                editorconfig-checker.enable = true;
                markdownlint.enable = true;
                treefmt.enable = true;
                typos.enable = true;
              };
            };

            devShells.default = pkgs.mkShell {
              inherit (config.pre-commit.devShell) shellHook nativeBuildInputs;
              inputsFrom = [
                config.pre-commit.devShell
                config.treefmt.build.devShell
              ];
              packages = with pkgs; [
                (mkGoEnv { pwd = ./.; })
                cobra-cli
                go-tools
                godef
                gomod2nix
                gopls
                gotools
              ];
            };
          };
      }
    );
}
