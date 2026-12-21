# SPDX-License-Identifier: MIT OR Apache-2.0
# Evaluates home/cbar.nix through a real home-manager configuration and asserts what a consumer's
# settings become: which files are written and where, whether a script is executable, and the
# shape of the optional systemd user service. `nix flake check` does not evaluate
# `homeManagerModules` on its own, so without this file the module would ship completely unproven.
{
  pkgs,
  home-manager,
  lib ? pkgs.lib,
}:
let
  support = import ./support.nix { inherit pkgs lib; };

  evalHome =
    extra:
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        ../home/cbar.nix
        {
          home.username = "nixdesktop-test";
          home.homeDirectory = "/home/nixdesktop-test";
          home.stateVersion = "25.05";
        }
        extra
      ];
    }).config;

  fakeCbar = pkgs.writeShellScriptBin "cbar" "true";

  disabled = evalHome { };

  enabled = evalHome {
    programs.cbar = {
      enable = true;
      package = null;
      systemd = false;
      config = {
        monitor = "DP-1";
      };
      launcher = {
        folders = [ "Code" ];
      };
      style = ".cbar { color: #fff; }";
      scripts."example.sh" = "#!/bin/sh\necho example";
      assets."example.txt" = "example asset";
    };
  };

  emptyFiles = evalHome {
    programs.cbar = {
      enable = true;
      package = null;
      config = null;
      launcher = null;
      style = "";
    };
  };

  withSystemd = evalHome {
    programs.cbar = {
      enable = true;
      package = fakeCbar;
      systemd = true;
    };
  };

  # A real home-manager configuration enforces its assertions by throwing, so the negative case
  # (which wants to READ the fired message) is evaluated against the shared host stub instead,
  # exactly as checks/desk.nix reads its own assertion messages. The stub declares just the host
  # options home/cbar.nix reads.
  cbarStub = { lib, ... }: {
    options = {
      xdg.configHome = lib.mkOption {
        type = lib.types.str;
        default = "/home/nixdesktop-test/.config";
      };
      xdg.configFile = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = { };
      };
      home.packages = lib.mkOption {
        type = lib.types.listOf lib.types.package;
        default = [ ];
      };
      systemd.user.services = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = { };
      };
      wayland.systemd.target = lib.mkOption {
        type = lib.types.str;
        default = "graphical-session.target";
      };
      wayland.windowManager.hyprland.enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
      };
      wayland.windowManager.sway.enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
      };
      wayland.windowManager.river.enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
      };
    };
  };

  evalStubbed =
    extra:
    (lib.evalModules {
      modules = [
        support.hostStub
        cbarStub
        ../home/cbar.nix
        { _module.args.pkgs = pkgs; }
        extra
      ];
    }).config;

  systemdWithoutPackage = evalStubbed {
    programs.cbar = {
      enable = true;
      package = null;
      systemd = true;
    };
  };

  results = {
    "disabled by default: no cbar files are written" =
      !(disabled.xdg.configFile ? "cbar/config.json")
      && !(disabled.xdg.configFile ? "cbar/launcher.json")
      && !(disabled.xdg.configFile ? "cbar/style.css");
    "disabled by default: no systemd user service appears" = !(disabled.systemd.user.services ? "cbar");
    # A real home-manager configuration has default packages of its own, so "nothing extra" is
    # proven by comparing against the disabled configuration rather than against the empty list.
    "disabled by default: no package is installed" = !(lib.elem fakeCbar disabled.home.packages);

    "enabled: all assertions pass" = support.firedMessages enabled == [ ];
    "enabled with no package: no package is installed" =
      enabled.home.packages == disabled.home.packages;
    "enabled: config, launcher and style are written below cbar/" =
      enabled.xdg.configFile ? "cbar/config.json"
      && enabled.xdg.configFile ? "cbar/launcher.json"
      && enabled.xdg.configFile ? "cbar/style.css";
    "enabled: a script is written below cbar/scripts/ and is executable" =
      enabled.xdg.configFile ? "cbar/scripts/example.sh"
      && enabled.xdg.configFile."cbar/scripts/example.sh".executable == true;
    # Home Manager fills in defaults for every file, assets included, leaving `executable` null
    # unless the module set it — so "not executable" is `executable != true` here.
    "enabled: an asset is written below cbar/ and is not executable" =
      enabled.xdg.configFile ? "cbar/example.txt"
      && enabled.xdg.configFile."cbar/example.txt".executable != true;
    "enabled: changing the config reloads the panel" =
      lib.hasInfix "cbar reload"
        enabled.xdg.configFile."cbar/config.json".onChange;
    "enabled: configDir and scriptsDir name the directories the files land in" =
      lib.hasSuffix "/cbar" enabled.programs.cbar.configDir
      && lib.hasSuffix "/cbar/scripts" enabled.programs.cbar.scriptsDir;
    "enabled without systemd: no systemd user service appears" =
      !(enabled.systemd.user.services ? "cbar");

    "empty style and null config and launcher: none of the three files is written" =
      !(emptyFiles.xdg.configFile ? "cbar/config.json")
      && !(emptyFiles.xdg.configFile ? "cbar/launcher.json")
      && !(emptyFiles.xdg.configFile ? "cbar/style.css");

    "systemd: all assertions pass" = support.firedMessages withSystemd == [ ];
    "systemd: the package is installed" = lib.elem fakeCbar withSystemd.home.packages;
    # Home Manager renders ExecStart as a one-element command list; ExecReload stays a string.
    "systemd: the service starts the daemon binary" = lib.hasSuffix "/bin/cbard" (
      lib.head withSystemd.systemd.user.services.cbar.Service.ExecStart
    );
    "systemd: the service reloads through the client binary" =
      lib.hasSuffix "/bin/cbar reload" withSystemd.systemd.user.services.cbar.Service.ExecReload;
    "systemd: the service only starts in a graphical session" =
      withSystemd.systemd.user.services.cbar.Unit.ConditionEnvironment == "WAYLAND_DISPLAY";
    "systemd: the service is part of and wanted by the tray target" =
      lib.elem "tray.target" withSystemd.systemd.user.services.cbar.Unit.PartOf
      && lib.elem "tray.target" withSystemd.systemd.user.services.cbar.Install.WantedBy;

    "systemd without a package is an assertion" =
      support.countMatching "programs.cbar.systemd" (support.firedMessages systemdWithoutPackage) > 0;
  };
in
support.report "cbar" results
