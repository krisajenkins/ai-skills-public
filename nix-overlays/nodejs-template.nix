final: prev: {
  package-name = prev.buildNpmPackage rec {
    pname = "package-name";
    version = "X.Y.Z";

    src = prev.fetchFromGitHub {
      owner = "github-owner";
      repo = "repo-name";
      rev = version;  # or "v${version}" if tags use v prefix
      hash = "sha256-...";  # Get with: nix-prefetch-git https://github.com/owner/repo --rev vX.Y.Z 2>/dev/null | jq -r .hash
    };

    npmDepsHash = "sha256-...";  # Use prev.lib.fakeHash initially, then build to get correct hash

    nodejs = prev.nodejs_22;  # Specify required Node.js version (nodejs_20, nodejs_22, etc.)

    # Uncomment if package-lock.json needs patching
    # postPatch = ''
    #   ${prev.jq}/bin/jq '.packages["path/to/package"].resolved = "https://registry.npmjs.org/package/-/package-version.tgz"' package-lock.json > package-lock.json.tmp
    #   ${prev.jq}/bin/jq '.packages["path/to/package"].integrity = "sha512-..."' package-lock.json.tmp > package-lock.json
    #   rm package-lock.json.tmp
    # '';

    npmBuildScript = "build";
    doCheck = false;

    # Customize if package needs special installation
    # installPhase = ''
    #   runHook preInstall
    #   mkdir -p $out/lib/node_modules/@scope/package $out/bin
    #   cp -r . $out/lib/node_modules/@scope/package/
    #   cat > $out/bin/package <<EOF
    # #!/usr/bin/env node
    # require('$out/lib/node_modules/@scope/package/dist/cli.js');
    # EOF
    #   chmod +x $out/bin/package
    #   runHook postInstall
    # '';

    meta = with prev.lib; {
      description = "Package description";
      homepage = "https://github.com/owner/repo";
      license = licenses.mit;
      mainProgram = "package-name";
    };
  };
}
