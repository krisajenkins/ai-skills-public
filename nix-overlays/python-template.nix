final: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (pythonFinal: pythonPrev: {
      package-name = pythonPrev.buildPythonPackage rec {
        pname = "package-name";
        version = "X.Y.Z";
        pyproject = true;

        src = pythonPrev.fetchPypi {
          inherit pname version;
          hash = "sha256-...";  # Use "" initially, build will fail with correct hash
        };

        build-system = with pythonPrev; [
          setuptools  # or: hatchling, flit-core, poetry-core
        ];

        dependencies = with pythonPrev; [
          # List runtime dependencies here
        ];

        # Optional: skip tests if they fail
        doCheck = false;

        pythonImportsCheck = [ "package_name" ];

        meta = with prev.lib; {
          description = "Package description";
          homepage = "https://github.com/owner/repo";
          license = licenses.mit;  # or: licenses.asl20, licenses.bsd3, etc.
        };
      };
    })
  ];
}
