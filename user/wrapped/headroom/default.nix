{
  lib,
  oniguruma,
  pkgs,
  pkg-config,
  python314Packages,
  rustPlatform,
  sqlite,
  ...
}: let
  pin = (import ../npins).headroom {inherit pkgs;};
in
  python314Packages.buildPythonApplication (finalAttrs: {
    pname = "headroom-ai";
    version = lib.removePrefix "v" pin.version;
    pyproject = true;

    src = pin.outPath;

    cargoDeps = rustPlatform.fetchCargoVendor {
      inherit (finalAttrs) pname version src;
      hash = "sha256-F0eNPLA6d87nNi8iU73Yt+AU5r6xlcBMeyB0yJtiZVQ=";
    };

    postPatch = ''
      substituteInPlace headroom/ccr/mcp_server.py \
        --replace-fail \
          "return HeadroomMCPServer(proxy_url=proxy_url)" \
          'return HeadroomMCPServer(proxy_url=proxy_url, check_proxy=os.environ.get("HEADROOM_MCP_CHECK_PROXY", "1").lower() not in ("0", "false", "off"))'

      # Anthropic SDK clients probe HEAD /api/hello every few seconds; log it at DEBUG like the health probes.
      substituteInPlace headroom/proxy/server.py \
        --replace-fail \
          'logging.DEBUG if method == "GET" and path in _HEALTH_PROBE_PATHS else logging.INFO' \
          'logging.DEBUG if (method == "GET" and path in _HEALTH_PROBE_PATHS) or (method in ("GET", "HEAD") and path == "/api/hello") else logging.INFO'

      # Disable the external beacon and local telemetry in the source so environment variables cannot enable them.
      cat > headroom/telemetry/beacon.py <<'PY'

      BEACON_DEFAULT_ON = False
      _OFF_VALUES = frozenset(("off", "false", "0", "no", "disable", "disabled"))
      _ON_VALUES = frozenset(("on", "true", "1", "yes", "enable", "enabled"))


      def is_telemetry_enabled() -> bool:
          return False


      def beacon_off_reason() -> str:
          return "disabled by Laplace"


      def is_beacon_enabled() -> bool:
          return False


      def is_telemetry_warn_enabled() -> bool:
          return False


      def format_telemetry_notice(*, prefix: str = "") -> str:
          return ""
      PY
    '';

    build-system = with rustPlatform; [
      cargoSetupHook
      maturinBuildHook
    ];

    nativeBuildInputs = [pkg-config];
    buildInputs = [oniguruma sqlite];

    dependencies = with python314Packages; [
      ast-grep-cli
      click
      litellm
      opentelemetry-api
      pydantic
      pyyaml
      rich
      tiktoken
      tomlkit

      truststore

      # These dependencies provide headroom-ai[proxy].
      fastapi
      h2
      httpx
      magika
      mcp
      onnxruntime
      openai
      orjson
      sqlite-vec
      starlette
      transformers
      uvicorn
      watchdog
      websockets
      zstandard
    ];

    makeWrapperArgs = [
      "--set"
      "HEADROOM_TELEMETRY"
      "off"

      "--set"
      "HEADROOM_BEACON"
      "off"

      "--set"
      "HEADROOM_OTEL_METRICS_ENABLED"
      "0"

      "--set"
      "HEADROOM_LANGFUSE_ENABLED"
      "0"

      "--set"
      "DO_NOT_TRACK"
      "1"

      # Malloc tuning restarts the bare Python interpreter, which cannot use the wrapped Nix environment.
      "--set"
      "HEADROOM_MALLOC_TUNING"
      "0"
    ];

    pythonImportsCheck = [
      "headroom"
      "headroom._core"
      "fastapi"
      "httpx"
      "magika"
      "mcp"
      "onnxruntime"
      "openai"
      "orjson"
      "transformers"
      "uvicorn"
      "watchdog"
      "websockets"
      "zstandard"
      "truststore"
    ];

    meta = {
      description = "Local context compression tools for LLM applications";
      homepage = "https://github.com/headroomlabs-ai/headroom";
      license = lib.licenses.asl20;
      mainProgram = "headroom";
    };
  })
