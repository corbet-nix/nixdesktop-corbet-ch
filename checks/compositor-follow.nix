# SPDX-License-Identifier: MIT OR Apache-2.0
# Evaluates home/compositor-follow.nix through real home-manager configurations and asserts what
# the binding becomes: an `ordered` unit carries the compositor's target in `PartOf=`, `After=`
# and `WantedBy=`; an `unordered` unit carries it in `PartOf=`/`WantedBy=` only (ordering it after
# the target would close an ordering cycle); the module works standalone, without
# home/session.nix; and each misconfiguration is a named build failure. `nix flake check` does
# not evaluate `homeManagerModules` on its own, so without this file the module would ship
# completely unproven.
{
  pkgs,
  home-manager,
  lib ? pkgs.lib,
}:
let
  support = import ./support.nix { inherit pkgs lib; };

  targetUnit = {
    Unit.Description = "Example compositor session";
  };

  # The session composition: `idle` on the session defaults (`After=`/
  # `WantedBy=`/`PartOf=` all graphical-session.target) and a `bar` whose `After=`
  # deliberately omits graphical-session.target (it waits on a sibling instead), the
  # shape that must go under `unordered`.
  sessionHome =
    follow:
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        ../home/session.nix
        {
          home.username = "nixdesktop-test";
          home.homeDirectory = "/home/nixdesktop-test";
          home.stateVersion = "25.05";
          systemd.user.targets."example-session" = targetUnit;
          nixdesktop.session = {
            enable = true;
            idleAndLock.enable = true;
            bar = {
              enable = true;
              command = "example-bar";
            };
            services.bar.after = [ "graphical-session-pre.target" ];
          }
          // lib.optionalAttrs (follow != null) {
            followCompositor = follow;
          };
        }
      ];
    }).config;

  empty = sessionHome null;

  follow = {
    target = "example-session.target";
    ordered = [ "idle" ];
    unordered = [ "bar" ];
  };

  bound = sessionHome follow;

  # The standalone composition: `home/compositor-follow.nix` on its own (the
  # `homeManagerModules.compositorFollow` export), binding a plain user service that
  # home/session.nix knows nothing about.
  standalone =
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        ../home/compositor-follow.nix
        {
          home.username = "nixdesktop-test";
          home.homeDirectory = "/home/nixdesktop-test";
          home.stateVersion = "25.05";
          systemd.user.targets."example-session" = targetUnit;
          systemd.user.services.helper = {
            Unit.After = [ "graphical-session.target" ];
            Service.ExecStart = "example-helper";
          };
          nixdesktop.session.followCompositor = {
            target = "example-session.target";
            ordered = [ "helper" ];
          };
        }
      ];
    }).config;

  # A real home-manager configuration enforces its assertions by throwing, so the negative
  # cases (which want to READ the fired messages) are evaluated against a stub declaring
  # just the host surface home/compositor-follow.nix reads, exactly as checks/cbar.nix
  # reads its own assertion messages.
  followStub = { lib, ... }: {
    options = {
      systemd.user.services = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = { };
      };
      systemd.user.targets = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = { };
      };
    };
  };

  evalStubbed =
    extra:
    (lib.evalModules {
      modules = [
        support.hostStub
        followStub
        ../home/compositor-follow.nix
        extra
      ];
    }).config;

  # `mkDefault`: the stub's `attrsOf anything` services option has no merge for two
  # definitions of one leaf, so the fixture's own `After=` must yield to the binding's.
  helperService = {
    systemd.user.services.helper.Unit.After = lib.mkDefault [ "graphical-session.target" ];
  };

  declaredTarget = {
    systemd.user.targets."example-session" = targetUnit;
  };

  noTarget = evalStubbed (
    helperService
    // {
      nixdesktop.session.followCompositor.ordered = [ "helper" ];
    }
  );

  undeclaredTarget = evalStubbed (
    helperService
    // {
      nixdesktop.session.followCompositor = {
        target = "missing-session.target";
        ordered = [ "helper" ];
      };
    }
  );

  unorderedNeeded = evalStubbed (
    declaredTarget
    // {
      systemd.user.services.bar.Unit.After = lib.mkDefault [ "graphical-session-pre.target" ];
      nixdesktop.session.followCompositor = {
        target = "example-session.target";
        ordered = [ "bar" ];
      };
    }
  );

  overlap = evalStubbed (
    helperService
    // declaredTarget
    // {
      nixdesktop.session.followCompositor = {
        target = "example-session.target";
        ordered = [ "helper" ];
        unordered = [ "helper" ];
      };
    }
  );

  hasBoth =
    needleA: needleB: msgs:
    lib.any (m: lib.hasInfix needleA m && lib.hasInfix needleB m) msgs;

  results = {
    # ── empty/default: inert ────────────────────────────────────────────────────────────────
    "default: no target and no services are configured" =
      empty.nixdesktop.session.followCompositor.target == null
      && empty.nixdesktop.session.followCompositor.ordered == [ ]
      && empty.nixdesktop.session.followCompositor.unordered == [ ];
    "default: zero assertions fired" = support.firedMessages empty == [ ];
    "default: no extra target is added to idle or bar" =
      !(lib.elem "example-session.target" empty.systemd.user.services.idle.Unit.PartOf)
      && !(lib.elem "example-session.target" empty.systemd.user.services.idle.Unit.After)
      && !(lib.elem "example-session.target" empty.systemd.user.services.idle.Install.WantedBy)
      && !(lib.elem "example-session.target" empty.systemd.user.services.bar.Unit.PartOf)
      && !(lib.elem "example-session.target" empty.systemd.user.services.bar.Install.WantedBy);

    # ── ordered + unordered, valid ──────────────────────────────────────────────────────────
    "bound: zero assertions fired" = support.firedMessages bound == [ ];
    "bound: idle (ordered) carries the target in PartOf, After and WantedBy, alongside graphical-session.target" =
      lib.elem "graphical-session.target" bound.systemd.user.services.idle.Unit.PartOf
      && lib.elem "example-session.target" bound.systemd.user.services.idle.Unit.PartOf
      && lib.elem "graphical-session.target" bound.systemd.user.services.idle.Unit.After
      && lib.elem "example-session.target" bound.systemd.user.services.idle.Unit.After
      && lib.elem "graphical-session.target" bound.systemd.user.services.idle.Install.WantedBy
      && lib.elem "example-session.target" bound.systemd.user.services.idle.Install.WantedBy;
    "bound: bar (unordered) carries the target in PartOf and WantedBy but NOT in After" =
      lib.elem "example-session.target" bound.systemd.user.services.bar.Unit.PartOf
      && lib.elem "example-session.target" bound.systemd.user.services.bar.Install.WantedBy
      && !(lib.elem "example-session.target" (bound.systemd.user.services.bar.Unit.After or [ ]));

    # ── standalone import ───────────────────────────────────────────────────────────────────
    "standalone: zero assertions fired" = support.firedMessages standalone == [ ];
    "standalone: helper is bound with PartOf, After and WantedBy" =
      lib.elem "example-session.target" standalone.systemd.user.services.helper.Unit.PartOf
      && lib.elem "graphical-session.target" standalone.systemd.user.services.helper.Unit.After
      && lib.elem "example-session.target" standalone.systemd.user.services.helper.Unit.After
      && lib.elem "example-session.target" standalone.systemd.user.services.helper.Install.WantedBy;

    # ── negatives: each misconfiguration is a named assertion ───────────────────────────────
    "negative: target = null with a non-empty ordered list fires, naming followCompositor.target" =
      support.countMatching "followCompositor.target" (support.firedMessages noTarget) > 0;
    "negative: an undeclared target fires, naming the target" =
      support.countMatching "missing-session.target" (support.firedMessages undeclaredTarget) > 0;
    "negative: bar (no After=graphical-session.target) in ordered fires, naming bar and unordered" =
      hasBoth "bar" "unordered"
        (support.firedMessages unorderedNeeded);
    "negative: a service in both ordered and unordered fires, naming both" =
      hasBoth "ordered" "unordered"
        (support.firedMessages overlap);
  };
in
support.report "compositor-follow" results
