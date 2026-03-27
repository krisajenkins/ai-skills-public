final: prev: {
  package-name = prev.buildGoModule rec {
    pname = "package-name";
    version = "X.Y.Z";

    src = prev.fetchFromGitHub {
      owner = "github-owner";
      repo = "repo-name";
      rev = "v${version}";
      hash = "sha256-...";  # Get with: nix-prefetch-git https://github.com/owner/repo --rev vX.Y.Z 2>/dev/null | jq -r .hash
    };

    vendorHash = "";  # Build will fail and show correct hash in error message

    # Uncomment if go.mod is in a subdirectory
    # modRoot = "./cmd/package-name";

    # Uncomment if you need to skip tests
    # doCheck = false;

    # Uncomment if package has subpackages to build
    # subPackages = [ "cmd/package-name" ];

    # Uncomment for build-time flags
    # ldflags = [
    #   "-s"
    #   "-w"
    #   "-X main.version=${version}"
    # ];

    meta = with prev.lib; {
      description = "Package description";
      homepage = "https://github.com/owner/repo";
      license = licenses.mit;  # or: licenses.asl20, licenses.bsd3, etc.
      mainProgram = "package-name";
    };
  };
}
