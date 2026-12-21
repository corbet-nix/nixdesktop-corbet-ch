# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/desk-ddc.nix — the NixOS host side of the desk suite's DDC/CI access.
#
# The user-plane modules (`homeManagerModules.desk` / `.deskUser`) run tools such
# as cddc, which open a display's DDC/CI bus through `/dev/i2c-*`. On a NixOS
# host those nodes are root-owned by default, and granting the broad `i2c`
# group would expose every bus on the machine. This module instead grants one
# named user access to named display DDC adapters only:
#
#   - `hardware.i2c` loads the `i2c-dev` kernel module, with its group set to
#     `group` (default `root`, so no new login group is created);
#   - one `udev` rule per entry in `adapterNames` matches on the adapter's
#     `ATTR{name}` — the stable key, since bus numbers change with probe
#     order — and sets owner, group and mode on the matching node only.
#
# Only adapters a consumer explicitly lists are exposed. SMBus, SPD and SMU
# buses are never matched unless a consumer names them, and the examples here
# name display DDC adapters only.
#
# A live switch on a running host loads `i2c-dev` and replaces the udev rules
# in the same transaction, in no fixed order: nodes created while udevd still
# holds the old rules keep the old ownership until the next boot. The
# `i2c-dev-rules-trigger` oneshot re-applies the rules to already-created
# nodes after modules-load and udevd, and restarts whenever the rules change,
# so a switch takes effect without a reboot. Re-running the rules on an
# existing device changes no hardware state.
{ lib, config, ... }:
let
  cfg = config.nixdesktop.desk.ddcAccess;
in
{
  options.nixdesktop.desk.ddcAccess = {
    enable = lib.mkEnableOption "grant one user read/write access to specific display DDC/CI i2c-dev adapters";

    owner = lib.mkOption {
      type = lib.types.str;
      example = "alice";
      description = "POSIX user granted ownership of the matching i2c-dev nodes.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "root";
      description = "Group set on hardware.i2c and the matching i2c-dev nodes (root avoids creating or requiring a new login group).";
    };

    mode = lib.mkOption {
      type = lib.types.str;
      default = "0660";
      description = "File mode applied to the matching i2c-dev nodes.";
    };

    adapterNames = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [
        "AMDGPU DM i2c hw bus*"
        "AMDGPU DM aux hw bus*"
      ];
      description = "udev ATTR{name} patterns of the display DDC adapters to expose (never SMBus or SMU buses).";
    };

    triggerOnSwitch = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Run a oneshot udevadm trigger for subsystem i2c-dev after modules-load and udevd, restarted whenever udev rules change.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.owner != "";
        message = "nixdesktop.desk.ddcAccess.owner must not be empty.";
      }
      {
        assertion = cfg.adapterNames != [ ];
        message = "nixdesktop.desk.ddcAccess.enable requires at least one adapter pattern in nixdesktop.desk.ddcAccess.adapterNames.";
      }
    ];

    hardware.i2c = {
      enable = true;
      inherit (cfg) group;
    };

    services.udev.extraRules = lib.concatMapStrings (
      name:
      ''SUBSYSTEM=="i2c-dev", ATTR{name}=="${name}", OWNER="${cfg.owner}", GROUP="${cfg.group}", MODE="${cfg.mode}"''
      + "\n"
    ) cfg.adapterNames;

    systemd.services.i2c-dev-rules-trigger = lib.mkIf cfg.triggerOnSwitch {
      description = "Apply i2c-dev udev rules (${cfg.owner} on declared display DDC buses) to existing nodes";
      wantedBy = [ "multi-user.target" ];
      after = [
        "systemd-modules-load.service"
        "systemd-udevd.service"
      ];
      wants = [ "systemd-modules-load.service" ];
      restartTriggers = [ config.environment.etc."udev/rules.d".source ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${config.systemd.package}/bin/udevadm trigger --action=add --subsystem-match=i2c-dev";
      };
    };
  };
}
