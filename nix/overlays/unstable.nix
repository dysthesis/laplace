# Remove the mistral-common override when nixpkgs-unstable has version 1.11 or newer.
inputs: final: _prev: let
  args = {
    system = final.stdenv.hostPlatform.system;
    overlays = [
      (unstableFinal: unstablePrev: {
        # MIOpen 7.2.3 and 7.2.4 use these inputs only for identical KDBs.
        # Share fetchurl too: equal fixed outputs can have distinct .drv paths.
        rocmPackages_7 =
          unstablePrev.rocmPackages_7
          // unstablePrev.rocmPackages_7.overrideScope (_: rocmPrev: {
            miopen =
              (rocmPrev.miopen.override {
                inherit (final) runCommand lbzip2 fetchurl;
              }).overrideAttrs (old: {
                postInstall =
                  (old.postInstall or "")
                  + import ../lib/deduplicate-data.nix {
                    directory = "share/miopen/db";
                    maxDepth = 1;
                    pattern = "./*.txt";
                  };
              });
          });

        # Remove when nixpkgs fixes OpenCode 2.2.5's frozen dependency hash.
        opencode = unstablePrev.opencode.overrideAttrs (old: {
          node_modules = old.node_modules.overrideAttrs {
            outputHash = "sha256-prx9dX7kUvs/E3zopkaPk5LXh3xJAy5sZeum/W8L7cA=";
          };
        });

        pythonPackagesExtensions =
          (unstablePrev.pythonPackagesExtensions or [])
          ++ [
            (pythonFinal: pythonPrev: {
              # Breaks a cycle: mocket tests -> fastapi tests -> logfire -> OTLP
              # exporters -> mocket.
              mocket = pythonPrev.mocket.overridePythonAttrs {doCheck = false;};

              # Remove these OpenTelemetry backports once nixpkgs has API >= 1.45.2.
              opentelemetry-api = pythonPrev.opentelemetry-api.overridePythonAttrs rec {
                version = "1.45.2";
                src = unstableFinal.fetchFromGitHub {
                  owner = "open-telemetry";
                  repo = "opentelemetry-python";
                  tag = "v${version}";
                  hash = "sha256-Ikcm5BvmMwL8GvaNwZlen55oTesFx9qOyJvEAnT2/r0=";
                };
              };
              opentelemetry-instrumentation = pythonPrev.opentelemetry-instrumentation.overridePythonAttrs (old: rec {
                version = "0.66b2";
                src = unstableFinal.fetchFromGitHub {
                  owner = "open-telemetry";
                  repo = "opentelemetry-python-contrib";
                  tag = "v${version}";
                  hash = "sha256-HGFhu+OcdFIYtrsv7ChGovLimaG+a1WM6rUtB+kxOUo=";
                };
                dependencies =
                  old.dependencies
                  ++ [
                    pythonFinal.opentelemetry-semantic-conventions
                    pythonFinal.packaging
                  ];
              });
              opentelemetry-exporter-otlp-common = pythonFinal.buildPythonPackage {
                pname = "opentelemetry-exporter-otlp-common";
                inherit (pythonFinal.opentelemetry-api) src;
                inherit (pythonFinal.opentelemetry-instrumentation) version;
                pyproject = true;
                sourceRoot = "${pythonFinal.opentelemetry-api.src.name}/exporter/opentelemetry-exporter-otlp-common";
                build-system = [pythonFinal.hatchling];
                dependencies = [pythonFinal.opentelemetry-sdk];
                nativeCheckInputs = with pythonFinal; [
                  mocket
                  opentelemetry-exporter-http-transport
                  pytestCheckHook
                  requests
                  urllib3
                ];
                pythonImportsCheck = ["opentelemetry.exporter.otlp.common"];
                meta =
                  pythonFinal.opentelemetry-api.meta
                  // {
                    description = "OpenTelemetry OTLP HTTP export utilities";
                    homepage = "https://github.com/open-telemetry/opentelemetry-python/tree/main/exporter/opentelemetry-exporter-otlp-common";
                  };
              };
              opentelemetry-exporter-otlp-proto-http = pythonPrev.opentelemetry-exporter-otlp-proto-http.overridePythonAttrs (old: {
                dependencies =
                  old.dependencies
                  ++ [
                    pythonFinal.opentelemetry-exporter-http-transport
                    pythonFinal.opentelemetry-exporter-otlp-common
                  ];
                nativeCheckInputs = old.nativeCheckInputs ++ [pythonFinal.mocket];
              });
              # Logfire 5.2 supports OTel 1.45 for MCP's tracing tests.
              logfire = pythonPrev.logfire.overridePythonAttrs (old: rec {
                version = "5.2.0";
                src = unstableFinal.fetchFromGitHub {
                  owner = "pydantic";
                  repo = "logfire";
                  tag = "v${version}";
                  hash = "sha256-gNwsuP2EiFynlDAT8C7cw5+/pj91X2VZ4ZOj3xlGfJA=";
                };
                dependencies =
                  old.dependencies
                  ++ [
                    pythonFinal.opentelemetry-api
                    pythonFinal.opentelemetry-semantic-conventions
                    pythonFinal.requests
                  ];
              });

              # transformers 5.5 uses ReasoningEffort from mistral-common 1.11.
              mistral-common = pythonPrev.mistral-common.overridePythonAttrs (old: rec {
                version = "1.11.1";
                src = unstableFinal.fetchFromGitHub {
                  owner = "mistralai";
                  repo = "mistral-common";
                  tag = "v${version}";
                  hash = "sha256-wmU5keSAVLYD5LUkqKjNrXbKWxLHpXOEjUjCRCFsqN4=";
                };
                dependencies = (old.dependencies or []) ++ [pythonPrev.pycountry];
                disabledTestPaths = (old.disabledTestPaths or []) ++ ["tests/guidance"];
              });
            })
          ];
      })
    ];
  };
  mkUnstable = config: import inputs.nixpkgs-unstable (args // {inherit config;});
in {
  unstable = mkUnstable final.config;
  unstableCpu = mkUnstable (final.config
    // {
      rocmSupport = false;
      cudaSupport = false;
    });
}
