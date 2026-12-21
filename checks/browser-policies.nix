# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/browser-policies.nix — proves modules/browser-policies.nix against a
# REAL `system-manager.lib.makeSystemConfig` AND a REAL `nixpkgs.lib.nixosSystem`
# evaluation, mirroring checks/theming-environment.nix (the system-manager
# idiom) and checks/file-manager.nix (the NixOS idiom). The claim this module
# makes is that `environment.etc."<path>" = { mode; text; }` type-checks
# against each plane's own real `environment.etc` option and renders the exact
# JSON both browsers read — a stub would accept either write and prove nothing
# about the real option shapes.
#
# NEGATIVE FIXTURES: `makeSystemConfig` gates its whole return value on its
# own assertions (`returnIfNoAssertions`), so a failing assertion makes
# `.config` unreachable there. The named assertion MESSAGES are read back
# through the `support.hostStub` plane instead, where assertions land without
# gating — exactly the pattern checks/oo7-memlock.nix uses.
#
# `bitwarden.baseUrl` deliberately has NO default. The negative-eval proof
# forces a whole config with the extension enabled and `baseUrl` omitted, and
# fails unless evaluation throws.
{
  pkgs,
  nixpkgs,
  system,
  systemManagerLib,
  lib ? pkgs.lib,
}:
let
  support = import ./support.nix { inherit pkgs lib; };
  inherit (support) report;

  bwChromiumId = "nngceckbapebfimnlniiiahkandclblb";
  bwFirefoxId = "{446900e4-71c2-419f-a6a7-df9c091e268b}";
  extraChromiumId = "exampleextensionid0000000000000a";
  vaultUrl = "https://vault.example.com";

  fullSettings = {
    nixdesktop.browserPolicies = {
      enable = true;
      disablePasswordManager = true;
      disableAutofill = true;
      bitwarden.enable = true;
      bitwarden.baseUrl = vaultUrl;
      chromium.extensions.${extraChromiumId} = {
        installation_mode = "normal_installed";
        update_url = "https://clients2.google.com/service/update2/crx";
      };
    };
  };

  chromiumOnlySettings = {
    nixdesktop.browserPolicies = {
      enable = true;
      firefox.enable = false;
      bitwarden.enable = false;
    };
  };

  badSettings = {
    nixdesktop.browserPolicies = {
      enable = true;
      bitwarden.enable = true;
      bitwarden.baseUrl = "not-a-url";
      chromium.fileName = "bad.txt";
    };
  };

  # Bitwarden on, `baseUrl` field simply absent — no default may rescue this.
  noBaseUrlSettings = {
    nixdesktop.browserPolicies = {
      enable = true;
      bitwarden.enable = true;
    };
  };

  # ── the two real planes ─────────────────────────────────────────────────────
  systemManagerFor =
    settings:
    (systemManagerLib.makeSystemConfig {
      modules = [
        ../modules/browser-policies.nix
        { nixpkgs.hostPlatform = pkgs.system; }
        settings
      ];
    }).config;

  nixosFor =
    settings:
    (nixpkgs.lib.nixosSystem {
      inherit system;
      modules = [
        ../modules/browser-policies.nix
        {
          system.stateVersion = "24.11";
          boot.isContainer = true;
        }
        settings
      ];
    }).config;

  smDisabled = systemManagerFor { };
  smFull = systemManagerFor fullSettings;
  smChromiumOnly = systemManagerFor chromiumOnlySettings;
  nxDisabled = nixosFor { };
  nxFull = nixosFor fullSettings;
  nxChromiumOnly = nixosFor chromiumOnlySettings;

  chromiumJson =
    cfg:
    builtins.fromJSON cfg.environment.etc."chromium/policies/managed/10-nixdesktop-policy.json".text;
  firefoxJson =
    cfg: (builtins.fromJSON cfg.environment.etc."firefox/policies/policies.json".text).policies;

  # The same expectations on both planes; each is a function of one whole
  # real config, so a failure names the plane in its label below.
  disabledOk =
    cfg:
    !(cfg.environment.etc ? "chromium/policies/managed/10-nixdesktop-policy.json")
    && !(cfg.environment.etc ? "firefox/policies/policies.json");

  fullOk =
    cfg:
    let
      c = cfg.environment.etc."chromium/policies/managed/10-nixdesktop-policy.json";
      f = cfg.environment.etc."firefox/policies/policies.json";
      cp = chromiumJson cfg;
      fp = firefoxJson cfg;
      lockedPref =
        key: expected: fp.Preferences.${key}.Value == expected && fp.Preferences.${key}.Status == "locked";
    in
    c.mode == "0644"
    && f.mode == "0644"
    && lib.hasSuffix "\n" c.text
    && lib.hasSuffix "\n" f.text
    && cp.PasswordManagerEnabled == false
    && cp.PasswordLeakDetectionEnabled == false
    && cp.PasswordSharingEnabled == false
    && cp.PasswordManagerPasskeysEnabled == false
    && cp.AutofillAddressEnabled == false
    && cp.AutofillCreditCardEnabled == false
    && cp.ExtensionSettings.${bwChromiumId}.installation_mode == "force_installed"
    && cp.ExtensionSettings.${bwChromiumId}.toolbar_pin == "force_pinned"
    && cp.ExtensionSettings.${extraChromiumId}.installation_mode == "normal_installed"
    && cp."3rdparty".extensions.${bwChromiumId}.environment.base == vaultUrl
    && !(cp ? SyncDisabled)
    && fp.PasswordManagerEnabled == false
    && fp.OfferToSaveLogins == false
    && fp.DisableMasterPasswordCreation == true
    && fp.AutofillAddressEnabled == false
    && fp.AutofillCreditCardEnabled == false
    && lockedPref "signon.rememberSignons" false
    && lockedPref "signon.autofillForms" false
    && lockedPref "signon.generation.enabled" false
    && lockedPref "signon.management.page.breach-alerts.enabled" false
    && lockedPref "signon.firefoxRelay.feature" "disabled"
    && fp.ExtensionSettings.${bwFirefoxId}.installation_mode == "force_installed"
    && fp.ExtensionSettings.${bwFirefoxId}.default_area == "navbar"
    && fp."3rdparty".Extensions.${bwFirefoxId}.environment.base == vaultUrl
    && !(fp ? DisableFirefoxAccounts);

  chromiumOnlyOk =
    cfg:
    (cfg.environment.etc ? "chromium/policies/managed/10-nixdesktop-policy.json")
    && !(cfg.environment.etc ? "firefox/policies/policies.json");

  # ── the stub plane, for reading named assertion messages ────────────────────
  stubEtc =
    { lib, ... }:
    {
      options.environment.etc = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = { };
      };
    };
  stubFor =
    settings:
    (lib.evalModules {
      modules = [
        support.hostStub
        stubEtc
        ../modules/browser-policies.nix
        settings
      ];
    }).config;
  badMessages = support.firedMessages (stubFor badSettings);

  results = {
    "system-manager disabled by default: neither policy file" = disabledOk smDisabled;
    "nixos disabled by default: neither policy file" = disabledOk nxDisabled;

    "system-manager full: no assertions fire" = support.firedMessages smFull == [ ];
    "nixos full: no assertions fire" = support.firedMessages nxFull == [ ];
    "system-manager full: rendered Chromium and Firefox policy JSON" = fullOk smFull;
    "nixos full: rendered Chromium and Firefox policy JSON" = fullOk nxFull;

    "system-manager chromium-only: only Chromium written, baseUrl never forced" =
      chromiumOnlyOk smChromiumOnly;
    "nixos chromium-only: only Chromium written, baseUrl never forced" = chromiumOnlyOk nxChromiumOnly;
    "system-manager chromium-only: no assertions fire" = support.firedMessages smChromiumOnly == [ ];
    "nixos chromium-only: no assertions fire" = support.firedMessages nxChromiumOnly == [ ];

    "negative: bad fileName fires its named assertion" =
      support.countMatching "chromium.fileName must end in .json" badMessages == 1;
    "negative: bad baseUrl fires its named assertion" =
      support.countMatching "bitwarden.baseUrl must start with" badMessages == 1;

    "negative eval: Bitwarden enabled with baseUrl omitted fails evaluation" =
      !(builtins.tryEval (builtins.deepSeq (stubFor noBaseUrlSettings) true)).success;
  };
in
report "browser-policies" results
