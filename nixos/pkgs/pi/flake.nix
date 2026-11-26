{
  # pi + the plannotator CLI, built against our nixpkgs.
  # Upgrade both with ./update.sh (bumps nixpkgs/pi and the plannotator release).
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # pi/stable locks its own nixpkgs, which can ship an outdated Node (it pinned
    # 22.23.2, missing the Oct 2026 TLS fixes). Make it use ours instead.
    pi = {
      url = "github:earendil-works/pi/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, pi }:
    let
      systems = [ "aarch64-darwin" "x86_64-darwin" "x86_64-linux" "aarch64-linux" ];

      # Written by update.sh from the release's .sha256 assets.
      release = builtins.fromJSON (builtins.readFile ./plannotator.json);

      plannotator = { lib, stdenv, fetchurl, autoPatchelfHook }:
        let
          platform = {
            aarch64-darwin = "darwin-arm64";
            x86_64-darwin = "darwin-x64";
            x86_64-linux = "linux-x64";
            aarch64-linux = "linux-arm64";
          }.${stdenv.hostPlatform.system} or (throw "Unsupported system: ${stdenv.hostPlatform.system}");
        in
        stdenv.mkDerivation {
          pname = "plannotator";
          inherit (release) version;

          src = fetchurl {
            url = "https://github.com/backnotprop/plannotator/releases/download/v${release.version}/plannotator-${platform}";
            hash = release.hashes.${platform};
          };

          dontUnpack = true;
          # Bun standalone binary: the app is appended to the executable, stripping breaks it.
          dontStrip = true;
          nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];

          installPhase = ''
            runHook preInstall
            install -Dm755 $src $out/bin/plannotator
            runHook postInstall
          '';

          meta = {
            description = "Annotate and review agent plans and code";
            homepage = "https://github.com/backnotprop/plannotator";
            mainProgram = "plannotator";
            platforms = systems;
          };
        };
    in
    {
      packages = nixpkgs.lib.genAttrs systems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          self' = self.packages.${system};
        in
        {
          pi = pi.packages.${system}.default;
          plannotator = pkgs.callPackage plannotator {};
          # Single profile element with both.
          default = pkgs.buildEnv {
            name = "pi-with-plannotator";
            paths = [ self'.pi self'.plannotator ];
          };
        });
    };
}
