# SPDX-License-Identifier: MIT OR Apache-2.0
# Evaluates home/firefox-user-js.nix through real home-manager configurations and asserts
# what a consumer's settings become: the exact rendered `user.js` block (bool, int and
# string preferences in sorted order between the markers), the activation step's presence
# and its position in the DAG (after `writeBoundary`, before `reloadSystemd`, so it never
# depends on the session bus), and the rendered script's shape (every candidate profile
# directory, the legacy-block markers, store paths for every external tool). The named
# assertions fire exactly on the misconfigurations they name. `nix flake check` does not
# evaluate `homeManagerModules` on its own, so without this file the module would ship
# completely unproven.
{
  pkgs,
  home-manager,
  lib ? pkgs.lib,
}:
let
  support = import ./support.nix { inherit pkgs lib; };

  evalHome =
    extra:
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        ../home/firefox-user-js.nix
        {
          home.username = "nixdesktop-test";
          home.homeDirectory = "/home/nixdesktop-test";
          home.stateVersion = "25.05";
        }
        extra
      ];
    }).config;

  # A real home-manager configuration enforces its assertions by throwing, so the negative
  # cases (which want to READ the fired messages) are evaluated against the shared host
  # stub, exactly as checks/cbar.nix and checks/compositor-follow.nix read theirs. The
  # stub declares just the one host surface home/firefox-user-js.nix writes.
  userJsStub = { lib, ... }: {
    options.home.activation = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
    };
  };

  evalStubbed =
    extra:
    (lib.evalModules {
      modules = [
        support.hostStub
        userJsStub
        ../home/firefox-user-js.nix
        extra
      ];
    }).config;

  disabled = evalHome { };

  # One legacy marker pair, as a consumer migrating off an earlier hand-written block
  # would declare it: fictional wording, standing in for whatever the old block used.
  legacyBegin = "// --- legacy-example: managed by hand, do not edit between the markers ---";
  legacyEnd = "// --- end legacy-example ---";

  enabled = evalHome {
    nixdesktop.firefox.userJs = {
      enable = true;
      preferences = {
        "browser.startup.homepage" = "about:blank";
        "network.trr.mode" = 5;
        "remote.prefs.recommended" = false;
      };
      legacyBlocks = [
        {
          begin = legacyBegin;
          end = legacyEnd;
        }
      ];
    };
  };

  noPreferences = evalStubbed {
    nixdesktop.firefox.userJs.enable = true;
  };

  emptyMarker = evalStubbed {
    nixdesktop.firefox.userJs = {
      enable = true;
      marker = "";
      preferences.network.trr.mode = 5;
    };
  };

  noProfileDirs = evalStubbed {
    nixdesktop.firefox.userJs = {
      enable = true;
      profileDirs = [ ];
      preferences.network.trr.mode = 5;
    };
  };

  dag = home-manager.lib.hm.dag;

  # The names of the activation steps in the order home-manager runs them; a cycle is a
  # failed topoSort, which the checks below read as "not positioned".
  orderOf =
    activation:
    let
      sorted = dag.topoSort activation;
    in
    if sorted ? result then map (e: e.name) sorted.result else [ ];

  order = orderOf enabled.home.activation;
  indexOf = name: lib.lists.findFirstIndex (n: n == name) null order;

  beforeAfter =
    indexOf "writeBoundary" != null
    && indexOf "nixdesktopFirefoxUserJs" != null
    && indexOf "reloadSystemd" != null
    && indexOf "writeBoundary" < indexOf "nixdesktopFirefoxUserJs"
    && indexOf "nixdesktopFirefoxUserJs" < indexOf "reloadSystemd";

  renderedBlock = enabled.nixdesktop.firefox.userJs.renderedBlock;
  renderedScript = enabled.nixdesktop.firefox.userJs.renderedScript;

  expectedBlock = ''
    // --- nixdesktop-firefox-user-js: managed by Home Manager, do not edit between the markers ---
    user_pref("browser.startup.homepage", "about:blank");
    user_pref("network.trr.mode", 5);
    user_pref("remote.prefs.recommended", false);
    // --- end nixdesktop-firefox-user-js ---
  '';

  results = {
    # ── disabled by default: inert ────────────────────────────────────────────────────────
    "disabled by default: no activation step is declared" =
      !(disabled.home.activation ? nixdesktopFirefoxUserJs);
    "disabled by default: zero assertions fired" = support.firedMessages disabled == [ ];

    # ── enabled, with bool/int/string preferences and one legacy block ───────────────────
    "enabled: zero assertions fired" = support.firedMessages enabled == [ ];
    "enabled: the rendered block is exactly the marker pair around the three preferences, in sorted order" =
      renderedBlock == expectedBlock;
    "enabled: the rendered block begins with the begin marker" =
      lib.hasPrefix "// --- nixdesktop-firefox-user-js: managed by Home Manager, do not edit between the markers ---\n" renderedBlock;
    "enabled: the rendered block ends with the end marker and a newline" =
      lib.hasSuffix "// --- end nixdesktop-firefox-user-js ---\n" renderedBlock;
    "enabled: the rendered block carries the string preference verbatim" =
      lib.hasInfix "user_pref(\"browser.startup.homepage\", \"about:blank\");" renderedBlock;
    "enabled: the rendered block carries the int preference verbatim" =
      lib.hasInfix "user_pref(\"network.trr.mode\", 5);" renderedBlock;
    "enabled: the rendered block carries the bool preference verbatim" =
      lib.hasInfix "user_pref(\"remote.prefs.recommended\", false);" renderedBlock;
    "enabled: the activation step is declared" = enabled.home.activation ? nixdesktopFirefoxUserJs;
    "enabled: the activation step sorts after writeBoundary and before reloadSystemd" = beforeAfter;
    "enabled: the rendered script checks both default candidate profile directories" =
      lib.hasInfix ".config/mozilla/firefox" renderedScript
      && lib.hasInfix ".mozilla/firefox" renderedScript;
    "enabled: the rendered script references the legacy block's begin and end markers" =
      lib.hasInfix legacyBegin renderedScript && lib.hasInfix legacyEnd renderedScript;
    # `lib.hasInfix` builds a regex from its needle, and a regex may not refer to a
    # store path — so the store paths are matched by their `/bin/<tool>` suffixes,
    # and each of those packages' own output path is separately required to be one.
    "enabled: the rendered script uses store paths for awk, mktemp, cmp, chmod and mv" =
      lib.hasInfix "/bin/awk" renderedScript
      && lib.hasInfix "/bin/mktemp" renderedScript
      && lib.hasInfix "/bin/cmp" renderedScript
      && lib.hasInfix "/bin/chmod" renderedScript
      && lib.hasInfix "/bin/mv" renderedScript
      && lib.hasPrefix "/nix/store/" "${pkgs.gawk}"
      && lib.hasPrefix "/nix/store/" "${pkgs.coreutils}"
      && lib.hasPrefix "/nix/store/" "${pkgs.diffutils}";
    "enabled: the rendered script contains no bare /usr/bin/ path" =
      !(lib.hasInfix "/usr/bin/" renderedScript);

    # ── negatives: each misconfiguration is a named assertion ─────────────────────────────
    "negative: enable with no preferences fires, naming preferences" =
      support.countMatching "preferences" (support.firedMessages noPreferences) > 0;
    "negative: an empty marker fires, naming marker" =
      support.countMatching "marker" (support.firedMessages emptyMarker) > 0;
    "negative: an empty profileDirs list fires, naming profileDirs" =
      support.countMatching "profileDirs" (support.firedMessages noProfileDirs) > 0;
  };
in
support.report "firefox-user-js" results
