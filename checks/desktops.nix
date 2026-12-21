# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/desktops.nix — proves modules/desktops.nix, the fleet-wide desktop
# registry, against a REAL `nixpkgs.lib.nixosSystem`, a REAL
# `systemManagerLib.makeSystemConfig` and a REAL
# `home-manager.lib.homeManagerConfiguration` evaluation — the only module
# exported on all three planes, so the same fixture must land identically on
# each. `nix flake check` verifies it IS a module on each plane but never
# evaluates `nixdesktop.desktops` or its duplicate-accent assertion, so
# without this file the hex type-check and the uniqueness assertion would
# ship completely unproven.
#
# The duplicate-accent case is read back through the `support.hostStub`
# plane (via `support.evalWith`), where assertions land without gating the
# whole config the way the real planes gate theirs: exactly one fired
# message, naming the duplicate accent, is the point. The invalid-accent
# cases never reach `assertions` at all — they are rejected by the
# `strMatching "#[0-9a-fA-F]{6}"` type — so they are proven with
# `support.evalThrows` over a fully forced config.
#
# `support.report` returns `pkgs.emptyFile`, a fixed-output derivation, so
# the aarch64 marker is substituted rather than built on an x86_64 host:
# this check decides everything at evaluation time and builds nothing.
{
  pkgs,
  nixpkgs,
  system,
  systemManagerLib,
  home-manager,
  lib ? pkgs.lib,
}:
let
  support = import ./support.nix { inherit pkgs lib; };
  inherit (support) report;

  # One identical fixture on every plane: `laptop` fully spelled out,
  # `workstation` relying on the defaults (empty `addresses`, null
  # `description`). Only RFC 5737 / RFC 3849 documentation addresses.
  fixture = {
    nixdesktop.desktops = {
      laptop = {
        accent = "#15803D";
        addresses = [
          "192.0.2.10"
          "2001:db8::10"
        ];
        description = "primary laptop";
      };
      workstation = {
        accent = "#B45309";
      };
    };
  };

  expected = {
    laptop = {
      accent = "#15803D";
      addresses = [
        "192.0.2.10"
        "2001:db8::10"
      ];
      description = "primary laptop";
    };
    workstation = {
      accent = "#B45309";
      addresses = [ ];
      description = null;
    };
  };

  nixosConfig =
    (nixpkgs.lib.nixosSystem {
      inherit system;
      modules = [
        ../modules/desktops.nix
        {
          system.stateVersion = "24.11";
          boot.isContainer = true;
        }
        fixture
      ];
    }).config;

  systemManagerConfig =
    (systemManagerLib.makeSystemConfig {
      modules = [
        ../modules/desktops.nix
        { nixpkgs.hostPlatform = pkgs.system; }
        fixture
      ];
    }).config;

  homeManagerConfig =
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        ../modules/desktops.nix
        {
          home.username = "nixdesktop-test";
          home.homeDirectory = "/home/nixdesktop-test";
          home.stateVersion = "25.05";
        }
        fixture
      ];
    }).config;

  emptyDefault = support.evalWith [ ../modules/desktops.nix ];

  duplicateMessages = support.firedMessages (
    support.evalWith [
      ../modules/desktops.nix
      {
        nixdesktop.desktops = {
          laptop.accent = "#15803D";
          workstation.accent = "#15803D";
        };
      }
    ]
  );

  results = {
    "empty default: no desktops are registered" = emptyDefault.nixdesktop.desktops == { };
    "empty default: no assertion fires" = support.firedMessages emptyDefault == [ ];

    "valid registry: no assertion fires on the NixOS plane" = support.firedMessages nixosConfig == [ ];
    "valid registry: no assertion fires on the system-manager plane" =
      support.firedMessages systemManagerConfig == [ ];
    "valid registry: no assertion fires on the home-manager plane" =
      support.firedMessages homeManagerConfig == [ ];

    "valid registry: the NixOS plane sees the fixture exactly as declared" =
      nixosConfig.nixdesktop.desktops == expected;
    "valid registry: the system-manager plane sees the fixture exactly as declared" =
      systemManagerConfig.nixdesktop.desktops == expected;
    "valid registry: the home-manager plane sees the fixture exactly as declared" =
      homeManagerConfig.nixdesktop.desktops == expected;
    "valid registry: all three planes agree on the registry" =
      nixosConfig.nixdesktop.desktops == systemManagerConfig.nixdesktop.desktops
      && systemManagerConfig.nixdesktop.desktops == homeManagerConfig.nixdesktop.desktops;
    "valid registry: unstated fields take their defaults" =
      nixosConfig.nixdesktop.desktops.workstation.addresses == [ ]
      && nixosConfig.nixdesktop.desktops.workstation.description == null;

    "duplicate accent: exactly one assertion fires" = lib.length duplicateMessages == 1;
    "duplicate accent: the fired assertion names the duplicate and the colour" =
      support.countMatching "duplicate accent" duplicateMessages == 1
      && lib.any (m: lib.hasInfix "#15803D" m) duplicateMessages;

    "invalid accent: a named colour is rejected at type-check" = support.evalThrows [
      ../modules/desktops.nix
      { nixdesktop.desktops.laptop.accent = "green"; }
    ];
    "invalid accent: an 8-digit #RRGGBBAA value is rejected at type-check" = support.evalThrows [
      ../modules/desktops.nix
      { nixdesktop.desktops.laptop.accent = "#15803DFF"; }
    ];
    "invalid accent: a value without the leading # is rejected at type-check" = support.evalThrows [
      ../modules/desktops.nix
      { nixdesktop.desktops.laptop.accent = "15803D"; }
    ];
    "invalid accent: a desktop without an accent is rejected at type-check" = support.evalThrows [
      ../modules/desktops.nix
      { nixdesktop.desktops.laptop.description = "primary laptop"; }
    ];
  };
in
report "desktops" results
