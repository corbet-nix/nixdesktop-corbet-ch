# SPDX-License-Identifier: MIT OR Apache-2.0
# home/firefox-user-js.nix — maintain a marker-delimited `user_pref(...)` block in the
# default Firefox profile's `user.js`.
#
# WHY THIS EXISTS. On a workstation where Firefox is installed by the system package
# manager, Home Manager's `programs.firefox` is deliberately not enabled: it would pull a
# second, nixpkgs-built Firefox and take over `profiles.ini`. The browser is therefore
# configured the way Firefox itself reads configuration at startup — a `user.js` file in
# the profile directory — but a profile directory is per-install, machine-local state that
# no dotfile symlink under `$HOME` can name in advance. This module bridges that gap at
# activation time: it discovers the default profile from `profiles.ini` (the `[Install*]`
# `Default=` entry of the install that owns the directory, falling back to the `[Profile*]`
# section marked `Default=1`), and maintains exactly one marker-delimited block of
# `user_pref(name, value);` lines in that profile's `user.js`. Everything outside the
# markers — lines a user wrote by hand, lines other tooling wrote — is never touched.
#
# THE MECHANISM, in the order the activation script performs it for every candidate
# profile directory that has a `profiles.ini`:
#
#   1. resolve the default profile with awk (the two passes above);
#   2. write the existing `user.js`, minus every managed block (the current marker pair
#      and each `legacyBlocks` pair, so migrating off an earlier hand-written block strips
#      it cleanly on the first switch), to a temp file in the profile directory;
#   3. append the rendered block;
#   4. if the result is byte-identical to the existing file, discard the temp file;
#      otherwise chmod it 0644 and atomically rename it over `user.js`.
#
# The temp file lives in the profile directory itself, so the rename is same-filesystem
# and a crash mid-write can never leave a truncated `user.js` behind. When no candidate
# directory holds a profile the step logs a notice and succeeds — Firefox being absent is
# not an activation failure.
#
# ORDERING. The step is declared `entryBetween [ "reloadSystemd" ] [ "writeBoundary" ]`:
# it needs no systemd and no session bus, so it runs before `reloadSystemd` and still
# converges on a home where the systemd reload fails for unrelated reasons.
#
# `renderedBlock` and `renderedScript` are read-only options carrying the exact texts the
# step writes, so a check (or a consumer) can inspect them by pure evaluation, without
# running an activation.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.nixdesktop.firefox.userJs;

  begin = "// --- ${cfg.marker}: managed by Home Manager, do not edit between the markers ---";
  end = "// --- end ${cfg.marker} ---";

  # `builtins.toJSON` renders each value in Firefox's own syntax (strings double-quoted,
  # booleans `true`/`false`, integers bare), and `mapAttrsToList` walks attribute names in
  # sorted order, so the block is deterministic for a given `preferences`.
  prefLines = lib.mapAttrsToList (
    name: value: "user_pref(${builtins.toJSON name}, ${builtins.toJSON value});"
  ) cfg.preferences;

  blockText = lib.concatStringsSep "\n" ([ begin ] ++ prefLines ++ [ end ]) + "\n";

  stripBlocks = [ { inherit begin end; } ] ++ cfg.legacyBlocks;

  awkBin = "${pkgs.gawk}/bin/awk";
  stripProgram = "$0 == b { skip = 1; next } skip && $0 == e { skip = 0; next } !skip { print }";

  # One awk pass per strip block. The first pass reads the existing `user.js` into the
  # temp file; each later pass rewrites the temp file through a sibling temp file, so
  # lines outside every marker pair survive untouched, in order.
  stripPasses = lib.concatStringsSep "" (
    lib.imap0 (
      i: blk:
      if i == 0 then
        ''
          ${awkBin} -v b=${lib.escapeShellArg blk.begin} -v e=${lib.escapeShellArg blk.end} '${stripProgram}' "$ff_user" >"$ff_tmp"
        ''
      else
        ''
          ${awkBin} -v b=${lib.escapeShellArg blk.begin} -v e=${lib.escapeShellArg blk.end} '${stripProgram}' "$ff_tmp" >"$ff_tmp.next"
          ${pkgs.coreutils}/bin/mv -f "$ff_tmp.next" "$ff_tmp"
        ''
    ) stripBlocks
  );

  scriptText = ''
    for ff_rel in ${lib.concatStringsSep " " (map lib.escapeShellArg cfg.profileDirs)}; do
      ff_dir="$HOME/$ff_rel"
      ff_ini="$ff_dir/profiles.ini"
      [ -f "$ff_ini" ] || continue
      # the default profile of the install, else the profile marked Default=1
      ff_profile="$(${awkBin} -F= '/^\[Install/ { i = 1; next } /^\[/ { i = 0 } i && $1 == "Default" { print $2; exit }' "$ff_ini")"
      if [ -z "$ff_profile" ]; then
        ff_profile="$(${awkBin} -F= '/^\[Profile/ { p = "" } $1 == "Path" { p = $2 } $1 == "Default" && $2 == 1 { print p; exit }' "$ff_ini")"
      fi
      if [ -n "$ff_profile" ] && [ -d "$ff_dir/$ff_profile" ]; then
        ff_user="$ff_dir/$ff_profile/user.js"
        ff_tmp="$(${pkgs.coreutils}/bin/mktemp "$ff_dir/$ff_profile/.user.js.XXXXXX")"
        # the file without any earlier managed block, then the current block
        if [ -f "$ff_user" ]; then
    ${stripPasses}        fi
        printf '%s' ${lib.escapeShellArg blockText} >>"$ff_tmp"
        if [ -f "$ff_user" ] && ${pkgs.diffutils}/bin/cmp -s "$ff_tmp" "$ff_user"; then
          ${pkgs.coreutils}/bin/rm -f "$ff_tmp"
        else
          ${pkgs.coreutils}/bin/chmod 0644 "$ff_tmp"
          ${pkgs.coreutils}/bin/mv -f "$ff_tmp" "$ff_user"
          echo "nixdesktopFirefoxUserJs: $ff_user now carries the managed block (effective at the next Firefox start)"
        fi
        ff_done=1
      fi
    done
    if [ -z "''${ff_done:-}" ]; then
      echo "nixdesktopFirefoxUserJs: no Firefox profile found, nothing to do" >&2
    fi
  '';
in
{
  options.nixdesktop.firefox.userJs = {
    enable = lib.mkEnableOption "maintain a marker-delimited user.js preference block in the default Firefox profile";

    marker = lib.mkOption {
      type = lib.types.str;
      default = "nixdesktop-firefox-user-js";
      description = "Identifier used in the begin/end comment markers delimiting the managed user.js block.";
    };

    preferences = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.oneOf [
          lib.types.bool
          lib.types.int
          lib.types.str
        ]
      );
      default = { };
      example = {
        "network.trr.mode" = 5;
        "remote.prefs.recommended" = false;
      };
      description = "Firefox preferences written as user_pref(name, value); inside the managed block.";
    };

    profileDirs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        ".config/mozilla/firefox"
        ".mozilla/firefox"
      ];
      description = "Candidate Firefox profile directories relative to $HOME checked for profiles.ini.";
    };

    legacyBlocks = lib.mkOption {
      type = lib.types.listOf (
        lib.types.submodule {
          options = {
            begin = lib.mkOption { type = lib.types.str; };
            end = lib.mkOption { type = lib.types.str; };
          };
        }
      );
      default = [ ];
      description = "Optional earlier marker pairs stripped from user.js before writing the current managed block (for zero-residue migrations).";
    };

    renderedBlock = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      description = "Exact marker-delimited user.js block rendered from marker and preferences, exposed for pure-eval inspection.";
    };

    renderedScript = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      description = "Exact activation shell script text, exposed for pure-eval inspection.";
    };
  };

  # Definitions rather than option `default`s: `readOnly` rejects a second definition, so
  # defining the rendered texts here makes a consumer's attempt to write them a build
  # failure (a `default` would have been silently replaceable — the same reasoning as the
  # derived options in modules/session.nix). They are defined unconditionally, so they are
  # inspectable whether or not the step is enabled; the module function arguments they
  # close over are lazy, so nothing is rendered until a consumer forces them.
  config = lib.mkMerge [
    {
      nixdesktop.firefox.userJs.renderedBlock = blockText;
      nixdesktop.firefox.userJs.renderedScript = scriptText;
    }
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = cfg.marker != "";
          message = "nixdesktop.firefox.userJs.marker must not be empty.";
        }
        {
          assertion = cfg.profileDirs != [ ];
          message = "nixdesktop.firefox.userJs.profileDirs must contain at least one directory.";
        }
        {
          assertion = cfg.preferences != { };
          message = "nixdesktop.firefox.userJs.enable requires at least one entry in nixdesktop.firefox.userJs.preferences.";
        }
      ];

      home.activation.nixdesktopFirefoxUserJs =
        lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "writeBoundary" ]
          scriptText;
    })
  ];
}
