# SPDX-License-Identifier: MIT OR Apache-2.0
# Evaluates modules/desk-ddc.nix as a REAL NixOS system and proves the host-side
# DDC/CI wiring downstream of the module's own options: `hardware.i2c` (and the
# `i2c-dev` kernel module it loads), the rendered `services.udev.extraRules`
# lines, and the `i2c-dev-rules-trigger` oneshot. A stub declaring those
# options as `attrsOf anything` would accept the module's writes and prove
# nothing about what nixpkgs actually does with them — the same reasoning as
# checks/file-manager.nix and checks/input-substrate.nix.
{
  pkgs,
  nixpkgs,
  system,
  lib ? pkgs.lib,
}:
let
  support = import ./support.nix { inherit pkgs lib; };
  inherit (support) report;

  configFor =
    settings:
    (nixpkgs.lib.nixosSystem {
      inherit system;
      modules = [
        ../modules/desk-ddc.nix
        {
          system.stateVersion = "24.11";
          boot.isContainer = true;
        }
        settings
      ];
    }).config;

  adapterNames = [
    "AMDGPU DM i2c hw bus*"
    "AMDGPU DM aux hw bus*"
    "AST DDC bus"
  ];

  expectedRule =
    name: ''SUBSYSTEM=="i2c-dev", ATTR{name}=="${name}", OWNER="alice", GROUP="root", MODE="0660"'';

  expectedRules = map expectedRule adapterNames;

  # `services.udev.extraRules` is not ours alone: nixpkgs' own udev module
  # appends its stock rules to the same string. What this module controls is
  # which `i2c-dev` lines appear, so the check filters to those rather than
  # asserting equality against the whole rendered string.
  ruleLines =
    cfg:
    lib.filter (line: lib.hasPrefix ''SUBSYSTEM=="i2c-dev"'' line) (
      lib.splitString "\n" cfg.services.udev.extraRules
    );

  enabledSettings = {
    nixdesktop.desk.ddcAccess = {
      enable = true;
      owner = "alice";
      inherit adapterNames;
    };
  };

  disabled = configFor { };
  enabled = configFor enabledSettings;
  noTrigger = configFor {
    nixdesktop.desk.ddcAccess = {
      enable = true;
      owner = "alice";
      inherit adapterNames;
      triggerOnSwitch = false;
    };
  };
  emptyAdapters = configFor {
    nixdesktop.desk.ddcAccess = {
      enable = true;
      owner = "alice";
      adapterNames = [ ];
    };
  };

  triggerUnit = enabled.systemd.services.i2c-dev-rules-trigger;

  results = {
    # ── DISABLED BY DEFAULT ───────────────────────────────────────────────────
    "disabled by default: hardware.i2c stays off" = disabled.hardware.i2c.enable == false;

    "...and no i2c-dev-rules-trigger unit exists" =
      !(disabled.systemd.services ? i2c-dev-rules-trigger);

    "...and no i2c-dev udev rule is rendered" = ruleLines disabled == [ ];

    # ── ENABLED ───────────────────────────────────────────────────────────────
    "enabled: no assertions fire" = support.firedMessages enabled == [ ];

    "enabled: hardware.i2c is on, with the root group" =
      enabled.hardware.i2c.enable && enabled.hardware.i2c.group == "root";

    "...which loads the i2c-dev kernel module" = lib.elem "i2c-dev" enabled.boot.kernelModules;

    "enabled: exactly the three declared display DDC adapters get a udev rule" =
      ruleLines enabled == expectedRules;

    "...and no SMBus (PIIX4) or SMU bus is mentioned" =
      lib.length (lib.splitString "PIIX4" enabled.services.udev.extraRules) == 1
      && lib.length (lib.splitString "SMU" enabled.services.udev.extraRules) == 1;

    "enabled: the rules-trigger unit exists" = enabled.systemd.services ? i2c-dev-rules-trigger;

    "...as a oneshot that remains after exit" =
      triggerUnit.serviceConfig.Type == "oneshot" && triggerUnit.serviceConfig.RemainAfterExit;

    "...wanted by multi-user.target" = lib.elem "multi-user.target" triggerUnit.wantedBy;

    "...ordered after modules-load and udevd" =
      lib.elem "systemd-modules-load.service" triggerUnit.after
      && lib.elem "systemd-udevd.service" triggerUnit.after;

    "...running udevadm trigger for the existing i2c-dev nodes" =
      lib.hasSuffix "/bin/udevadm trigger --action=add --subsystem-match=i2c-dev" triggerUnit.serviceConfig.ExecStart;

    "...restarted whenever the udev rules change" = triggerUnit ? restartTriggers;

    # ── triggerOnSwitch = false ───────────────────────────────────────────────
    "triggerOnSwitch = false: no rules-trigger unit" =
      !(noTrigger.systemd.services ? i2c-dev-rules-trigger);

    "...while hardware.i2c and the udev rules still render" =
      noTrigger.hardware.i2c.enable && ruleLines noTrigger == expectedRules;

    # ── NEGATIVE ──────────────────────────────────────────────────────────────
    "negative: empty adapterNames fires its named assertion" =
      support.countMatching "adapterNames" (support.firedMessages emptyAdapters) > 0;
  };
in
report "desk-ddc" results
