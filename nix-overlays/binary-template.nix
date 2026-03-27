final: prev: {
  package-name = prev.stdenv.mkDerivation rec {
    pname = "package-name";
    version = "X.Y.Z";

    src = prev.fetchurl {
      url = "https://example.com/releases/${version}/package-${version}.tar.gz";
      hash = "sha256-...";  # Get with: nix-prefetch-url URL, then: nix hash convert sha256:HASH
    };

    # Uncomment if tarball has a wrapper directory
    # sourceRoot = "package-${version}";

    nativeBuildInputs = [ prev.makeWrapper ];

    # Uncomment if binary needs runtime dependencies
    # buildInputs = [ prev.openssl prev.zlib ];

    installPhase = ''
      runHook preInstall

      mkdir -p $out/bin $out/lib/package-name

      # Copy all files to lib directory
      cp -r * $out/lib/package-name/

      # Create wrapper for the main executable
      makeWrapper $out/lib/package-name/bin/package-name $out/bin/package-name \
        --prefix PATH : ${prev.lib.makeBinPath [ prev.nodejs ]}
        # Add other runtime dependencies as needed:
        # --prefix LD_LIBRARY_PATH : ${prev.lib.makeLibraryPath [ prev.openssl ]}

      runHook postInstall
    '';

    meta = with prev.lib; {
      description = "Package description";
      homepage = "https://example.com";
      license = licenses.mit;  # or licenses.unfree for proprietary
      platforms = [ "aarch64-darwin" "x86_64-darwin" "x86_64-linux" "aarch64-linux" ];
      mainProgram = "package-name";
    };
  };
}
