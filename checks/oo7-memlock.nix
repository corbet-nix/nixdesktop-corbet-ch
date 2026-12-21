# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/oo7-memlock.nix — proves modules/oo7-memlock.nix against a REAL
# `system-manager.lib.makeSystemConfig` evaluation, mirroring
# checks/theming-environment.nix. `makeSystemConfig` declares
# `options.assertions` directly, so no `support.hostStub` is composed here.
#
# NEGATIVE FIXTURES: `makeSystemConfig` gates its whole return value on its
# own assertions (`returnIfNoAssertions`), so a failing assertion makes
# `.config` unreachable — the throw IS the proof on the real plane, checked
# with `builtins.seq` + `tryEval` exactly as checks/launcher.nix's fourth
# layer does. The named assertion MESSAGE is read back through the
# `support.hostStub` plane instead, where assertions do not gate.
{
  pkgs,
  systemManagerLib,
  lib ? pkgs.lib,
}:
let
  support = import ./support.nix { inherit pkgs lib; };
  inherit (support) report;

  configFor =
    settings:
    (systemManagerLib.makeSystemConfig {
      modules = [
        ../modules/oo7-memlock.nix
        {
          nixpkgs.hostPlatform = pkgs.system;
        }
        settings
      ];
    }).config;

  disabled = configFor { };
  enabledAlice = configFor {
    nixdesktop.oo7.memlock = {
      enable = true;
      user = "alice";
      expectedUid = 1000;
    };
  };
  enabledBob = configFor {
    nixdesktop.oo7.memlock = {
      enable = true;
      user = "bob";
      expectedUid = null;
      dropInName = "50-custom-oo7.conf";
      defaultLimit = "16M";
    };
  };
  # Raw `makeSystemConfig` return values (never `.config`): the throw on the
  # gated return value is the negative proof — see the header.
  systemFor =
    settings:
    systemManagerLib.makeSystemConfig {
      modules = [
        ../modules/oo7-memlock.nix
        {
          nixpkgs.hostPlatform = pkgs.system;
        }
        settings
      ];
    };
  failsSystemManager = settings: !(builtins.tryEval (builtins.seq (systemFor settings) true)).success;

  badSettings = {
    nixdesktop.oo7.memlock = {
      enable = true;
      user = "alice";
    };
  };
  badDefaultLimitSettings = lib.recursiveUpdate badSettings {
    nixdesktop.oo7.memlock.defaultLimit = "infinity";
  };
  badDropInNameSettings = lib.recursiveUpdate badSettings {
    nixdesktop.oo7.memlock.dropInName = "badname";
  };

  # The stub plane, for reading the named assertion messages back. The
  # extra option surface is what the module writes into (`environment.etc`,
  # `systemd.services`), declared as `attrsOf anything` — the stub exists
  # only to let assertions be read, not to prove the real option shapes
  # (the real `makeSystemConfig` fixtures above prove those).
  stubHost =
    { lib, ... }:
    {
      options = {
        environment.etc = lib.mkOption {
          type = lib.types.attrsOf lib.types.anything;
          default = { };
        };
        systemd.services = lib.mkOption {
          type = lib.types.attrsOf lib.types.anything;
          default = { };
        };
      };
    };
  stubFor =
    settings:
    (lib.evalModules {
      modules = [
        support.hostStub
        stubHost
        ../modules/oo7-memlock.nix
        settings
      ];
      specialArgs = { inherit pkgs; };
    }).config;
  badDefaultLimit = stubFor badDefaultLimitSettings;
  badDropInName = stubFor badDropInNameSettings;

  defaultDropIn = "40-nixdesktop-oo7-memlock.conf";
  aliceScript = enabledAlice.nixdesktop.oo7.memlock.renderedScript;
  bobScript = enabledBob.nixdesktop.oo7.memlock.renderedScript;
  aliceConvergence = enabledAlice.systemd.services.oo7-user-manager-memlock-convergence;
  bobConvergence = enabledBob.systemd.services.oo7-user-manager-memlock-convergence;
in
report "oo7-memlock" {
  # Disabled by default: nothing rendered.
  "disabled: no user@ drop-in" =
    !(disabled.environment.etc ? "systemd/system/user@.service.d/${defaultDropIn}");
  "disabled: no user.conf drop-in" =
    !(disabled.environment.etc ? "systemd/user.conf.d/${defaultDropIn}");
  "disabled: no convergence service" =
    !(disabled.systemd.services ? "oo7-user-manager-memlock-convergence");

  # Enabled for alice with an expected UID.
  "enabled alice: no assertions fired" = support.firedMessages enabledAlice == [ ];
  "enabled alice: both drop-ins exist under the default name" =
    (enabledAlice.environment.etc ? "systemd/system/user@.service.d/${defaultDropIn}")
    && (enabledAlice.environment.etc ? "systemd/user.conf.d/${defaultDropIn}");
  "enabled alice: both drop-ins replaceExisting" =
    enabledAlice.environment.etc."systemd/system/user@.service.d/${defaultDropIn}".replaceExisting
    == true
    && enabledAlice.environment.etc."systemd/user.conf.d/${defaultDropIn}".replaceExisting == true;
  "enabled alice: user@ drop-in raises the hard ceiling" =
    let
      text = enabledAlice.environment.etc."systemd/system/user@.service.d/${defaultDropIn}".text;
    in
    lib.hasInfix "[Service]" text && lib.hasInfix "LimitMEMLOCK=infinity" text;
  "enabled alice: user.conf drop-in keeps ordinary services at 8M" =
    let
      text = enabledAlice.environment.etc."systemd/user.conf.d/${defaultDropIn}".text;
    in
    lib.hasInfix "[Manager]" text
    && lib.hasInfix "DefaultLimitMEMLOCK=8M" text
    && !(lib.hasInfix "DefaultLimitMEMLOCK=infinity" text);
  "enabled alice: convergence is an inactive oneshot ordered on sysinit-reactivation.target" =
    lib.elem "sysinit-reactivation.target" aliceConvergence.requiredBy
    && lib.elem "sysinit-reactivation.target" aliceConvergence.before
    && lib.elem "user@1000.service" aliceConvergence.after
    && aliceConvergence.serviceConfig.Type == "oneshot"
    && !(aliceConvergence.serviceConfig.RemainAfterExit or false);
  "enabled alice: script resolves the UID, checks 1000, raises and verifies the live manager" =
    lib.hasInfix "id -u alice" aliceScript
    && lib.hasInfix "1000" aliceScript
    && lib.hasInfix "prlimit" aliceScript
    && lib.hasInfix "--memlock=unlimited:unlimited" aliceScript
    && lib.hasInfix "/proc/$manager_pid/limits" aliceScript;
  "enabled alice: script stays off the user plane" =
    !(lib.hasInfix "oo7-daemon.service" aliceScript) && !(lib.hasInfix "VmLck" aliceScript);

  # Enabled for bob with custom names and no expected UID.
  "enabled bob: drop-ins land at the custom name with a 16M default" =
    (enabledBob.environment.etc ? "systemd/user.conf.d/50-custom-oo7.conf")
    && (enabledBob.environment.etc ? "systemd/system/user@.service.d/50-custom-oo7.conf")
    &&
      lib.hasInfix "DefaultLimitMEMLOCK=16M"
        enabledBob.environment.etc."systemd/user.conf.d/50-custom-oo7.conf".text;
  "enabled bob: no after ordering and the UID is resolved dynamically" =
    bobConvergence.after == [ ]
    && lib.hasInfix "id -u bob" bobScript
    && !(lib.hasInfix ''"$target_uid" == "'' bobScript);

  # Negative assertions: the real plane throws outright, the stub plane
  # names the exact message that fired.
  "negative: defaultLimit=infinity fails the whole makeSystemConfig build" =
    failsSystemManager badDefaultLimitSettings;
  "negative: defaultLimit=infinity fires its named assertion" =
    support.countMatching "defaultLimit must be a finite limit" (support.firedMessages badDefaultLimit)
    > 0;
  "negative: dropInName without .conf fails the whole makeSystemConfig build" =
    failsSystemManager badDropInNameSettings;
  "negative: dropInName without .conf fires its named assertion" =
    support.countMatching "dropInName must end with .conf" (support.firedMessages badDropInName) > 0;
}
