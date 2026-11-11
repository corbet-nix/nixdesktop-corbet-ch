# SPDX-License-Identifier: MIT OR Apache-2.0
# nixdesktop.desk, plain-user sink: the desk suite's per-machine components (cddc, ckvm) as ordinary systemd user
# services wanted by default.target, for a host with NO compositor session (the server: there cddc and ckvm only read
# udev and DDC and publish verdicts; the nixdesktop session module is not imported). A compositor seat uses ./desk.nix
# instead. Options, data and the command lines are the shared core, ./desk-common.nix.
{ config, lib, ... }:
let
  # Restarted on failure with a spacing wide enough that a crash loop cannot exhaust the start limit within seconds.
  userUnit = u: {
    Unit = {
      Description = u.description;
      StartLimitIntervalSec = 60;
      StartLimitBurst = 10;
    } // lib.optionalAttrs (u.after != [ ]) { After = u.after; Wants = u.after; }
      // lib.optionalAttrs (u.partOf != [ ]) { PartOf = u.partOf; };
    Service = {
      ExecStart = u.command;
      Restart = "on-failure";
      RestartSec = "3s";
    } // lib.optionalAttrs (u.environment != { }) { Environment = lib.mapAttrsToList (k: v: "${k}=${v}") u.environment; };
    Install.WantedBy = [ "default.target" ];
  };
in
{
  imports = [ ./desk-common.nix ];

  config.systemd.user.services = lib.mapAttrs (_: userUnit) config.nixdesktop.desk.units;
}
