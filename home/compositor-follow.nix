# SPDX-License-Identifier: MIT OR Apache-2.0
# home/compositor-follow.nix — bind named user services to a compositor's own
# session target, so restarting that target stops and restarts them with it.
#
# THE PROBLEM. `home/session.nix` binds its components to
# `graphical-session.target`. A compositor instance, however, is restarted by
# restarting its OWN session target (for example `example-session.target`),
# and that target is bound to `graphical-session.target` one way round only:
# restarting it need not restart `graphical-session.target`, so units that are
# only `PartOf=graphical-session.target` are left running against a dead
# compositor connection (or, for a oneshot latch, reported active with
# nothing behind them), and nothing pulls them back in.
#
# THE MECHANISM. This module adds the compositor's target to a named unit's
# `PartOf=`, `After=` and `Install.WantedBy=` lists (the unit option types
# concatenate, so `graphical-session.target` stays on every unit and teardown
# through it behaves as before):
#
#   ordered     PartOf + After + WantedBy the target. The `After=` matters:
#               without it, the target's own start job waits for the unit, so
#               a unit that legitimately blocks (a session gate) would hold up
#               restarting the target itself.
#   unordered   PartOf + WantedBy only. Required for every unit that does not
#               itself carry `After=graphical-session.target`: the
#               compositor's target is ordered after `graphical-session.target`
#               (it binds to it), and `graphical-session.target` is ordered
#               after the units it wants unless they are after it, so ordering
#               such a unit after the compositor's target closes an ordering
#               cycle -- and systemd answers a cycle by silently deleting a
#               start job rather than failing. This is the same shape
#               `home/session.nix`'s ordering-cycle guard exists for. An
#               `ordered` unit without `After=graphical-session.target` is
#               therefore a build error below.
#
# The units themselves are rendered elsewhere (by `home/session.nix` or
# directly by the consumer); this module only adds the target to their lists.
# A name listed here whose unit is not rendered at all would create a unit
# without an `ExecStart`, which home-manager rejects loudly at build time.
#
# When neither `ordered` nor `unordered` is set the module emits NOTHING, so
# importing it (as `home/session.nix` does) has zero effect for consumers who
# never name a service here.
{ config, lib, ... }:
let
  cfg = config.nixdesktop.session.followCompositor;

  active = cfg.ordered != [ ] || cfg.unordered != [ ];
  targetSet = cfg.target != null && cfg.target != "";
  targetName = if targetSet then lib.removeSuffix ".target" cfg.target else "";
  # For assertion messages only: interpolating a null `target` would throw
  # instead of reporting the "target must be set" assertion.
  targetDisplay = if targetSet then cfg.target else "<unset>";

  # A unit's existing `After=` list as configured by whoever rendered it
  # (home/session.nix's rendering already carries the graphical-session
  # default): a plain string, a list, or absent all normalise to a list.
  afterOf =
    name:
    let
      v = config.systemd.user.services.${name}.Unit.After or [ ];
    in
    if builtins.isList v then v else [ v ];

  # `ordered` names whose unit does not carry `After=graphical-session.target`:
  # ordering those after the compositor's target would close a cycle (see the
  # header), so they must be listed under `unordered` instead.
  unorderedByNeed = lib.filter (
    name: !(lib.elem "graphical-session.target" (afterOf name))
  ) cfg.ordered;

  overlap = lib.intersectLists cfg.ordered cfg.unordered;

  binding = withAfter: {
    Unit = {
      PartOf = [ cfg.target ];
    }
    // lib.optionalAttrs withAfter {
      After = [ cfg.target ];
    };
    Install.WantedBy = [ cfg.target ];
  };
in
{
  options.nixdesktop.session.followCompositor = {
    target = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "scroll-session.target";
      description = "User systemd target restarted with the compositor instance (must be declared in systemd.user.targets).";
    };

    ordered = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "idle" ];
      description = "User services (bare names without .service) bound to target with PartOf, After, and WantedBy.";
    };

    unordered = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "bar" ];
      description = "User services (bare names without .service) bound with PartOf and WantedBy only, for units that omit After=graphical-session.target so adding After=target would close an ordering cycle.";
    };
  };

  config = lib.mkIf active {
    systemd.user.services = lib.mkIf targetSet (
      lib.genAttrs cfg.ordered (_: binding true) // lib.genAttrs cfg.unordered (_: binding false)
    );

    assertions = [
      {
        assertion = targetSet;
        message = ''
          nixdesktop.session.followCompositor.target must be set when `ordered` or
          `unordered` is non-empty: without a target there is nothing to bind the
          named services to, and a compositor restart would leave them behind.
        '';
      }
      {
        assertion = !targetSet || (config.systemd.user.targets ? ${targetName});
        message = ''
          nixdesktop.session.followCompositor.target = "${targetDisplay}" is not
          declared in `systemd.user.targets`: the binding would do nothing and a
          compositor restart would leave the named services dead.
        '';
      }
      {
        assertion = unorderedByNeed == [ ];
        message = ''
          nixdesktop.session.followCompositor.ordered: ${lib.concatStringsSep ", " unorderedByNeed} lack After=graphical-session.target, so ordering them after
          ${targetDisplay} closes an ordering cycle (${targetDisplay} is ordered after
          graphical-session.target, which waits for them). List them under
          `unordered` instead.
        '';
      }
      {
        assertion = overlap == [ ];
        message = ''
          nixdesktop.session.followCompositor: ${lib.concatStringsSep ", " overlap}
          is listed in both `ordered` and `unordered`; a service may be bound one
          way or the other, not both.
        '';
      }
    ];
  };
}
