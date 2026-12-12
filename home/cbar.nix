# SPDX-License-Identifier: MIT OR Apache-2.0
# home/cbar.nix: `programs.cbar`, the cbar panel's home-manager module. It writes the panel's configuration, style, launcher
# configuration, helper scripts and assets below `~/.config/cbar`, and optionally a systemd user service. The panel is the
# released build of the cbar repository (`packages.x86_64-linux.cbar`, see pkgs/cbar); the consumer names the package. The
# features are fixed by the release: the build holds every default feature.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.programs.cbar;
  jsonFormat = pkgs.formats.json {};
  scriptFiles = lib.mapAttrs'
    (name: content: lib.nameValuePair "cbar/scripts/${name}" {
      text = content;
      executable = true;
    })
    cfg.scripts;
  assetFiles = lib.mapAttrs'
    (name: content: lib.nameValuePair "cbar/${name}" {text = content;})
    cfg.assets;
  inherit
    (lib)
    types
    mkOption
    mkEnableOption
    mkIf
    getExe
    ;
in {
  options.programs.cbar = {
    enable = mkEnableOption "cbar desktop panel";

    # No default: the consumer names the package (the one this flake builds as `packages.x86_64-linux.cbar`, or `null` for a
    # panel the system provides itself).
    package = mkOption {
      type = types.nullOr types.package;
      description = "The package for cbar to use.";
    };

    systemd = mkEnableOption "systemd service for cbar.";

    style = mkOption {
      type = types.either (types.lines) (types.path);
      default = "";
      description = "The stylesheet to apply to cbar.";
    };

    config = mkOption {
      type = jsonFormat.type;
      default = null;
      description = "The config to pass to cbar.";
    };

    launcher = mkOption {
      type = jsonFormat.type;
      default = null;
      description = "The integrated launcher's cbar-owned configuration.";
    };

    scripts = mkOption {
      type = types.attrsOf types.lines;
      default = {};
      description = "Executable helper scripts written below the cbar config directory.";
    };

    assets = mkOption {
      type = types.attrsOf types.lines;
      default = {};
      description = "Non-executable companion files written below the cbar config directory.";
    };

    configDir = mkOption {
      type = types.str;
      readOnly = true;
      default = "${config.xdg.configHome}/cbar";
      description = "The cbar configuration directory.";
    };

    scriptsDir = mkOption {
      type = types.str;
      readOnly = true;
      default = "${config.xdg.configHome}/cbar/scripts";
      description = "The cbar helper-script directory.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.systemd -> cfg.package != null;
        message = "`programs.cbar.systemd` cannot be true when `programs.cbar.package` is null";
      }
    ];

    home.packages = lib.optionals (cfg.package != null) [cfg.package];

    xdg.configFile = {
      "cbar/config.json" = mkIf (cfg.config != null) {
        onChange = ''
          if command -v cbar > /dev/null 2>&1; then
            cbar reload > /dev/null 2>&1 || true
          fi
        '';
        source = jsonFormat.generate "cbar-config" cfg.config;
      };

      "cbar/launcher.json" = mkIf (cfg.launcher != null) {
        source = jsonFormat.generate "cbar-launcher-config" cfg.launcher;
      };

      "cbar/style.css" = mkIf (cfg.style != "") (
        if builtins.isPath cfg.style || lib.isStorePath cfg.style
        then {source = cfg.style;}
        else {text = cfg.style;}
      );
    }
    // scriptFiles
    // assetFiles;

    systemd.user.services.cbar = mkIf cfg.systemd {
      Unit = {
        Description = "Cbar desktop panel";
        Documentation = "https://git.corbet.ch/corbet-fsl/cbar";
        PartOf = [
          config.wayland.systemd.target
          "tray.target"
        ];
        After = [config.wayland.systemd.target];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };

      Service = {
        ExecReload = "${getExe cfg.package} reload";
        # The daemon is `cbard`; `cbar` is the command-line client (used for reload above).
        ExecStart = "${cfg.package}/bin/cbard";
        KillMode = "mixed";
        Restart = "on-failure";
      };

      Install.WantedBy = [
        config.wayland.systemd.target
        "tray.target"
        (mkIf config.wayland.windowManager.hyprland.enable "hyprland-session.target")
        (mkIf config.wayland.windowManager.sway.enable "sway-session.target")
        (mkIf config.wayland.windowManager.river.enable "river-session.target")
      ];
    };
  };
}
