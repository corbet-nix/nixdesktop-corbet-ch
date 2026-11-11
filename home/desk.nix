# SPDX-License-Identifier: MIT OR Apache-2.0
# nixdesktop.desk, session sink: the desk suite's per-machine components (cddc, ckvm) as compositor-session components
# (nixdesktop.session.services: they restart with the compositor). For a host WITHOUT a compositor session use
# ./desk-user.nix instead. Options, data and the command lines are the shared core, ./desk-common.nix.
# The units' `after` is not passed on: the tools retry on their own (cwhr re-sends on every connect, cksk reconnects, ckvm waits
# for cddc's bus name) and the session's restart backoff covers a late peer; ordering them would also rewrite the running
# units of a seat that did not change.
{ config, lib, ... }:
{
  imports = [ ./desk-common.nix ];

  config.nixdesktop.session.services = lib.mapAttrs
    (_: u: {
      inherit (u) command description environment;
    } // lib.optionalAttrs (u.partOf != [ ]) {
      # The session module's own default, restated: a component follows the graphical session, and its peers.
      partOf = [ "graphical-session.target" ] ++ u.partOf;
    })
    config.nixdesktop.desk.units;
}
