# SPDX-License-Identifier: MIT OR Apache-2.0
# nixdesktop.desk, session sink: the desk suite's per-machine components (cddc, ckvm) as compositor-session components
# (nixdesktop.session.services: they restart with the compositor). For a host WITHOUT a compositor session use
# ./desk-user.nix instead. Options, data and the command lines are the shared core, ./desk-common.nix.
{ config, lib, ... }:
{
  imports = [ ./desk-common.nix ];

  config.nixdesktop.session.services =
    lib.mapAttrs (_: u: { inherit (u) command description; }) config.nixdesktop.desk.units;
}
