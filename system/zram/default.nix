{
  lib,
  config,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption mkDefault;
  inherit (lib.types) int nullOr str;
  cfg = config.laplace.zram;
in {
  options.laplace.zram = {
    enable = mkEnableOption "Whether or not to enable zram swap";
    memoryPercent = mkOption {
      type = int;
      description = "How many percent of the memory to allocate for zram swap";
      default = 50;
    };
    algorithm = mkOption {
      type = str;
      description = "Which compression algorithm to use for zram swap";
      default = "zstd";
    };
    residentPercent = mkOption {
      type = nullOr int;
      description = "Hard cap on RAM resident in zram as percent of RAM";
      default = null;
    };
  };
  config = mkIf cfg.enable {
    zramSwap = {
      enable = true;
      inherit (cfg) memoryPercent algorithm;
    };
    # zramSwap names its only device zram0.
    services.zram-generator.settings.zram0 = mkIf (cfg.residentPercent != null) {
      zram-resident-limit = "${toString cfg.residentPercent} / 100 * ram";
    };
    # Use compressed swap so ballooned guests keep less physical memory.
    # zram supports low-cost random access without page clusters.
    boot.kernel.sysctl = {
      "vm.swappiness" = mkDefault 180;
      "vm.page-cluster" = mkDefault 0;
    };
    boot = {
      kernelParams = [
        "zswap.enabled=0"
      ];
      kernelModules = [
        "zstd"
      ];
      initrd = {
        availableKernelModules = [
          "lz4"
          "zstd"
        ];
        kernelModules = [
          "zstd"
        ];
      };
    };
  };
}
