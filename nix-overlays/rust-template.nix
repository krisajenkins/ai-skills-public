final: prev: {
  package-name = prev.package-name.overrideAttrs (oldAttrs: rec {
    version = "X.Y.Z";
    src = prev.fetchFromGitHub {
      owner = "github-owner";
      repo = "repo-name";
      rev = "v${version}";
      hash = "sha256-...";  # Get with: nix-prefetch-git https://github.com/owner/repo --rev vX.Y.Z 2>/dev/null | jq -r .hash
    };
    cargoDeps = prev.rustPlatform.fetchCargoVendor {
      inherit src;
      hash = "sha256-...";  # Use prev.lib.fakeHash initially, then build to get correct hash
    };
  });
}
