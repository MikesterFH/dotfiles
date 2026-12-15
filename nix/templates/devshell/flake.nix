# Tools for this project only; direnv loads them on cd (`direnv allow` once).
# Without direnv: `nix develop`. Package names: https://search.nixos.org
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { nixpkgs, ... }: {
    devShells = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ] (system:
      let pkgs = nixpkgs.legacyPackages.${system}; in {
        default = pkgs.mkShell {
          packages = with pkgs; [
            just
          ];
          # Environment variables go here as plain attributes, e.g. RUST_LOG = "debug";
        };
      });
  };
}
