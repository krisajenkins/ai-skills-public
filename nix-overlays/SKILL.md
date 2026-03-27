---
name: nix-overlays
description: Create and manage Nix overlays for upgrading packages, adding missing packages, and extending nixpkgs. Use this skill when the user needs to create or modify Nix overlays, upgrade package versions, add new packages to their Nix flake, or troubleshoot overlay-related issues.
---

# Nix Overlays Skill

This skill helps you create and manage Nix overlays to customize, upgrade, or add packages to nixpkgs.

## When to Use This Skill

- Creating new overlays for upgrading package versions
- Adding packages not available in nixpkgs
- Troubleshooting overlay build errors
- Getting correct hashes for sources and dependencies
- Setting up Python, Rust, Node.js, or Go package overlays
- Managing overlay dependencies and ordering

## Overlay Patterns

### Rust Packages

Use `fetchCargoVendor` for Rust package dependencies:

```nix
final: prev: {
  package-name = prev.package-name.overrideAttrs (oldAttrs: rec {
    version = "X.Y.Z";
    src = prev.fetchFromGitHub {
      owner = "owner";
      repo = "repo";
      rev = "v${version}";
      hash = "sha256-...";  # Get with nix-prefetch-git
    };
    cargoDeps = prev.rustPlatform.fetchCargoVendor {
      inherit src;
      hash = "sha256-...";  # Use prev.lib.fakeHash initially
    };
  });
}
```

**Getting cargo vendor hash:**
1. Set `hash = prev.lib.fakeHash;`
2. Run `nix build .#default`
3. Use the "got:" hash from the error message

### Python Package Extensions

Use `pythonPackagesExtensions` to avoid conflicts:

```nix
final: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (pythonFinal: pythonPrev: {
      package-name = pythonPrev.buildPythonPackage rec {
        pname = "package-name";
        version = "X.Y.Z";
        pyproject = true;

        src = pythonPrev.fetchPypi {
          inherit pname version;
          hash = "sha256-...";  # Use "" initially
        };

        build-system = with pythonPrev; [
          setuptools  # or hatchling, flit-core
        ];

        dependencies = with pythonPrev; [
          # runtime dependencies
        ];

        pythonImportsCheck = [ "package_name" ];
      };
    })
  ];
}
```

### Python Package Upgrades

```nix
final: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (pythonFinal: pythonPrev: {
      existing-package = pythonPrev.existing-package.overridePythonAttrs (oldAttrs: rec {
        version = "X.Y.Z";
        src = prev.fetchFromGitHub {
          owner = "owner";
          repo = "repo";
          tag = "v${version}";
          hash = "sha256-...";
        };
        dependencies = (oldAttrs.dependencies or []) ++ (with pythonPrev; [
          new-dependency
        ]);
        doCheck = false;  # Skip if tests fail
      });
    })
  ];
}
```

### Python Wheel Packages

For packages with complex build dependencies, use pre-built wheels:

```nix
final: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (pythonFinal: pythonPrev: {
      package-name = pythonPrev.buildPythonPackage rec {
        pname = "package-name";
        version = "X.Y.Z";
        format = "wheel";

        src = pythonPrev.fetchPypi {
          pname = "package_name";  # PyPI may use underscores
          inherit version;
          format = "wheel";
          dist = "py3";
          python = "py3";
          hash = "sha256-...";
        };

        propagatedBuildInputs = with pythonPrev; [
          # dependencies
        ];

        doCheck = false;
        pythonImportsCheck = [ "package.name" ];
      };
    })
  ];
}
```

### Node.js Packages

Use `buildNpmPackage` for Node.js packages:

```nix
final: prev: {
  package-name = prev.buildNpmPackage rec {
    pname = "package-name";
    version = "X.Y.Z";

    src = prev.fetchFromGitHub {
      owner = "owner";
      repo = "repo";
      rev = version;
      hash = "sha256-...";
    };

    npmDepsHash = "sha256-...";  # Use prev.lib.fakeHash initially

    nodejs = prev.nodejs_22;  # Specify Node.js version

    # Patch package-lock.json if needed
    postPatch = ''
      ${prev.jq}/bin/jq '.packages["path/to/package"].resolved = "https://registry.npmjs.org/..."' package-lock.json > package-lock.json.tmp
      mv package-lock.json.tmp package-lock.json
    '';

    npmBuildScript = "build";
    doCheck = false;

    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib/node_modules/@scope/package $out/bin
      cp -r . $out/lib/node_modules/@scope/package/
      cat > $out/bin/package <<EOF
#!/usr/bin/env node
require('$out/lib/node_modules/@scope/package/path/to/cli.js');
EOF
      chmod +x $out/bin/package
      runHook postInstall
    '';
  };
}
```

**Getting npm integrity hashes:**
```bash
curl -s https://registry.npmjs.org/package/version | jq -r '.dist.integrity'
```

### Go Packages

Use `buildGoModule` for Go packages:

```nix
final: prev: {
  package-name = prev.buildGoModule rec {
    pname = "package-name";
    version = "X.Y.Z";

    src = prev.fetchFromGitHub {
      owner = "owner";
      repo = "repo";
      rev = "v${version}";
      hash = "sha256-...";
    };

    vendorHash = "";  # Build error will show correct hash

    modRoot = "./subdir";  # If go.mod is in subdirectory

    meta = with prev.lib; {
      description = "Package description";
      homepage = "https://example.com";
      license = licenses.mit;
    };
  };
}
```

### Pre-built Binaries

For pre-built binary distributions:

```nix
final: prev: {
  package-name = prev.stdenv.mkDerivation rec {
    pname = "package-name";
    version = "X.Y.Z";

    src = prev.fetchurl {
      url = "https://example.com/package.tar.gz";
      hash = "sha256-...";
    };

    sourceRoot = "dist-package";  # If tarball has wrapper dir

    nativeBuildInputs = [ prev.makeWrapper ];

    installPhase = ''
      runHook preInstall

      mkdir -p $out/bin $out/lib/package-name
      cp -r * $out/lib/package-name/

      makeWrapper $out/lib/package-name/binary $out/bin/binary \
        --prefix PATH : ${prev.lib.makeBinPath [ prev.nodejs ]}

      runHook postInstall
    '';

    meta = with prev.lib; {
      description = "Package description";
      homepage = "https://example.com";
      license = licenses.unfree;
      platforms = [ "aarch64-darwin" "x86_64-darwin" "x86_64-linux" "aarch64-linux" ];
      mainProgram = "binary";
    };
  };
}
```

## Getting Hashes

### GitHub Sources
```bash
nix-prefetch-git https://github.com/owner/repo --rev v1.0.0 2>/dev/null | jq -r .hash
```

### Rust Cargo Vendor
```nix
hash = prev.lib.fakeHash;  # Build will fail and show correct hash
```

### PyPI Packages
```nix
hash = "";  # Will show correct hash in error
```

### Pre-built Binaries
```bash
nix-prefetch-url https://example.com/package.tar.gz
nix hash convert sha256:HASH
```

## Workflow

1. **Create overlay file**: `overlays/package-name.nix`
2. **Track in VCS**: Files must be tracked for Nix flakes to see them
   - Git: `git add overlays/package-name.nix`
   - Jujutsu: `jj st` (automatically tracks new files in working copy)
3. **Import in flake.nix**: Add to overlays list (order matters - dependencies first)
4. **Add to package list**: Add package name to appropriate section in flake.nix
5. **Test build**: `nix build .#default`
6. **Install**: `nix profile upgrade nix-kris`

## Testing

```bash
# Build specific package
nix build .#package-name

# Check version
nix eval .#python3Packages.package-name.version

# Runtime test
./result/bin/package-name --version
```

## Common Issues

### Missing Dependencies
```nix
dependencies = (oldAttrs.dependencies or []) ++ (with pythonPrev; [
  new-dependency
]);
```

### Flake Not Seeing New Files
Files must be tracked in version control before Nix flakes can see them:
```bash
# Git
git add overlays/new-overlay.nix

# Jujutsu (jj) - files in working copy are automatically tracked
jj st  # Shows tracked files including new ones
```

### Wrong Hash Format
Convert hashes if needed:
```bash
nix hash convert sha256:OLD_HASH
```

## Overlay Ordering

In `flake.nix`, overlays must be ordered with dependencies first:

```nix
overlays = [
  (import ./overlays/base-dependency.nix)
  (import ./overlays/dependent-package.nix)
  (import ./overlays/final-package.nix)
];
```

## Build System Selection

### Python
- `setuptools` - Traditional setup.py
- `hatchling` - Modern build backend
- `flit-core` - Lightweight build backend

### Node.js
- Specify Node.js version: `nodejs = prev.nodejs_22;`
- Patch package-lock.json for missing integrity fields

## Best Practices

1. **Split complex overlays** - One file per package
2. **Use pythonPackagesExtensions** - Avoids conflicts
3. **Order matters** - Dependencies before dependents
4. **Choose right format** - Wheels for complex build requirements
5. **Document dependencies** - Note why each was added
6. **Test thoroughly** - Build and runtime checks
7. **Track files immediately** - Nix flakes won't see untracked files (use `git add` or `jj st`)

## Templates

Reference templates are available in:
- `rust-template.nix` - Rust package overlay template
- `python-template.nix` - Python package overlay template
- `nodejs-template.nix` - Node.js package overlay template
- `go-template.nix` - Go package overlay template
- `binary-template.nix` - Pre-built binary overlay template
