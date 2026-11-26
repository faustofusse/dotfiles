{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      plannotator-tui = { lib, rustPlatform, fetchFromGitHub, sqlite }:
        rustPlatform.buildRustPackage rec {
          pname = "plannotator-tui";
          version = "0.10.0";

          src = fetchFromGitHub {
            owner = "plannotator";
            repo = "plannotator-tui";
            rev = "v${version}";
            hash = "sha256-I5Gc/YdpybsWvgYNELKLSRGszFJBiyg4C/MKAAQ8CPo=";
          };

          cargoLock.lockFile = "${src}/Cargo.lock";

          # `last --pid` only read sessions/<pid>.json under CLAUDE_CONFIG_DIR (else ~/.claude).
          # Rex panes don't inherit the agent's CLAUDE_CONFIG_DIR, so agents on another profile
          # fell back to "newest transcript for this folder". Also check [last] claude_profile_dirs.
          patches = [ ./claude-profile-pid.patch ];

          cargoBuildFlags = [ "-p" "plannotator-tui" ];
          doCheck = false;
          buildInputs = [ sqlite ];

          # diffs-rs needs the libgit2 source vendored by libgit2-sys.
          preBuild = ''
            export LIBGIT2_NO_VENDOR=0
          '';

          meta = {
            description = "Annotate Markdown in the terminal and send the review to your agent";
            homepage = "https://github.com/plannotator/plannotator-tui";
            mainProgram = "plannotator-tui";
          };
        };

      systems = [ "aarch64-darwin" "x86_64-darwin" "x86_64-linux" "aarch64-linux" ];
    in
    {
      packages = nixpkgs.lib.genAttrs systems (system: {
        default = nixpkgs.legacyPackages.${system}.callPackage plannotator-tui {};
      });
    };
}
