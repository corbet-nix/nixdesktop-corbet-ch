# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/oo7-memlock.nix — raises the hard memlock ceiling for the live
# `user@<uid>.service` manager while keeping ordinary user services bounded,
# on the system-manager plane.
#
# oo7's user unit needs a larger memlock allowance than an ordinary user
# service, but an unprivileged user manager cannot raise a child's hard limit
# above the ceiling it inherited from `user@.service`. Two policy layers
# therefore stay separate: `user@` gets an unlimited hard ceiling through a
# vendor drop-in, while the user manager still hands ordinary children a
# finite `DefaultLimitMEMLOCK`.
#
# system-manager installs `/etc` before it reloads systemd and restarts
# `sysinit-reactivation.target` on every switch. The inactive oneshot below
# is required by that target, so it also repairs an already-running user
# manager after the new `user@` drop-in lands. It deliberately does not
# touch the oo7 daemon: the system and Home Manager receivers are
# independent, and making this stage depend on a not-yet-deployed user-unit
# drop-in would turn receiver ordering into an activation failure.
#
# System-manager only, like `modules/theming-environment.nix`, because it
# relies on system-manager's `environment.etc.*.replaceExisting = true` and
# on `sysinit-reactivation.target`.
{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.nixdesktop.oo7.memlock;

  # Optional expected-UID check, present only when `expectedUid` is set.
  # The UID itself is always resolved at run time via `id -u`; this fragment
  # merely pins the resolved value to the consumer's expectation.
  expectedUidCheck =
    if cfg.expectedUid != null then
      ''
        if ! [[ "$target_uid" == "${toString cfg.expectedUid}" ]]; then
          echo "oo7-memlock: expected uid ${toString cfg.expectedUid} for ${cfg.user}, got $target_uid" >&2
          exit 1
        fi
      ''
    else
      "";

  # The script TEXT, computed here rather than inline in the service below,
  # so it is also reachable as a plain string via `renderedScript` without
  # forcing a build — matching `modules/oo7-credential.nix`.
  scriptText = ''
    set -euo pipefail

    target_uid="$(${pkgs.coreutils}/bin/id -u ${lib.escapeShellArg cfg.user})"
    ${expectedUidCheck}
    manager_unit="user@$target_uid.service"
    manager_pid="$(${pkgs.systemd}/bin/systemctl show "$manager_unit" --property MainPID --value)"

    if [[ ! "$manager_pid" =~ ^[1-9][0-9]*$ || ! -r "/proc/$manager_pid/limits" ]]; then
      exit 0
    fi

    ${pkgs.util-linux}/bin/prlimit --pid "$manager_pid" --memlock=unlimited:unlimited
    manager_limit="$(${pkgs.gawk}/bin/awk '$1 == "Max" && $2 == "locked" && $3 == "memory" { print $4 ":" $5 }' "/proc/$manager_pid/limits")"
    if [[ "$manager_limit" != "unlimited:unlimited" ]]; then
      echo "oo7-memlock: failed to raise $manager_unit memlock ceiling (got $manager_limit)" >&2
      exit 1
    fi
  '';
in
{
  options.nixdesktop.oo7.memlock = {
    enable = lib.mkEnableOption "raise user@.service memlock ceiling for oo7 while preserving ordinary child defaults";

    user = lib.mkOption {
      type = lib.types.str;
      example = "alice";
      description = "User whose live user@<uid>.service manager is converged during activation.";
    };

    expectedUid = lib.mkOption {
      type = lib.types.nullOr lib.types.ints.positive;
      default = null;
      example = 1000;
      description = "Optional expected numeric UID for user; when set, orders the convergence oneshot after user@<uid>.service and fails if id -u differs.";
    };

    defaultLimit = lib.mkOption {
      type = lib.types.str;
      default = "8M";
      description = "DefaultLimitMEMLOCK value written to /etc/systemd/user.conf.d/<dropInName> for ordinary user services.";
    };

    dropInName = lib.mkOption {
      type = lib.types.str;
      default = "40-nixdesktop-oo7-memlock.conf";
      description = "Drop-in filename written under both systemd/system/user@.service.d/ and systemd/user.conf.d/.";
    };

    renderedScript = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      description = "Exact shell script text for the live-manager convergence oneshot, exposed for pure-eval inspection.";
    };
  };

  config = lib.mkMerge [
    { nixdesktop.oo7.memlock.renderedScript = scriptText; }
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = cfg.user != "";
          message = "nixdesktop.oo7.memlock.user must not be empty.";
        }
        {
          assertion = cfg.defaultLimit != "" && cfg.defaultLimit != "infinity";
          message = "nixdesktop.oo7.memlock.defaultLimit must be a finite limit (not empty or infinity) so ordinary user services stay bounded.";
        }
        {
          assertion = lib.hasSuffix ".conf" cfg.dropInName;
          message = "nixdesktop.oo7.memlock.dropInName must end with .conf.";
        }
      ];

      environment.etc."systemd/system/user@.service.d/${cfg.dropInName}" = {
        replaceExisting = true;
        text = "[Service]\nLimitMEMLOCK=infinity\n";
      };

      environment.etc."systemd/user.conf.d/${cfg.dropInName}" = {
        replaceExisting = true;
        text = "[Manager]\nDefaultLimitMEMLOCK=${cfg.defaultLimit}\n";
      };

      systemd.services.oo7-user-manager-memlock-convergence = {
        description = "Converge the live ${cfg.user} user manager memlock ceiling";
        requiredBy = [ "sysinit-reactivation.target" ];
        before = [ "sysinit-reactivation.target" ];
        after = lib.optionals (cfg.expectedUid != null) [
          "user@${toString cfg.expectedUid}.service"
        ];
        serviceConfig.Type = "oneshot";
        script = scriptText;
      };
    })
  ];
}
