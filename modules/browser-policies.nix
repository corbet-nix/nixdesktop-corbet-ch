# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/browser-policies.nix — renders the managed (enterprise) policy files
# both browsers read system-wide: Chromium's `/etc/chromium/policies/managed/*.json`
# and Firefox's `/etc/firefox/policies/policies.json`. Both files are plain JSON
# written through `environment.etc`, which NixOS and system-manager render
# identically, so one module serves both planes and is exported as both
# `nixosModules.browserPolicies` and `systemManagerModules.browserPolicies`.
#
# The reusable mechanism lives here and the values do not: disabling the
# built-in password managers and autofill, force-installing a password-manager
# extension with its vault URL pre-set in managed storage, and the escape
# hatches (`extraPolicies`, per-browser `extensions`/`managedStorage`, Firefox
# `lockedPreferences`) are all options. The vault URL in particular has NO
# default — a host that enables the extension must supply its own, and a host
# that does not enable it never forces the option at all (see the laziness
# guard in `config` below).
#
# `ExtensionSettings` rather than the older extension-install forcelist: it is
# the form that can also pin the extension's toolbar button, which neither
# browser's forcelist spelling can express. Browser sync is deliberately not
# touched — no `SyncDisabled`, no `DisableFirefoxAccounts` is ever written.
{ lib, config, ... }:
let
  cfg = config.nixdesktop.browserPolicies;

  locked = value: {
    Value = value;
    Status = "locked";
  };

  # ── Chromium ────────────────────────────────────────────────────────────────
  chromiumExtensionSettings = lib.recursiveUpdate (lib.optionalAttrs cfg.bitwarden.enable {
    ${cfg.bitwarden.chromiumId} = {
      installation_mode = "force_installed";
      update_url = cfg.bitwarden.chromiumUpdateUrl;
    }
    // lib.optionalAttrs cfg.bitwarden.pinToolbar {
      toolbar_pin = "force_pinned";
    };
  }) cfg.chromium.extensions;

  chromiumManagedStorage = lib.recursiveUpdate (lib.optionalAttrs cfg.bitwarden.enable {
    ${cfg.bitwarden.chromiumId} = {
      environment.base = cfg.bitwarden.baseUrl;
    };
  }) cfg.chromium.managedStorage;

  chromiumPolicy =
    cfg.chromium.extraPolicies
    // lib.optionalAttrs cfg.disablePasswordManager {
      PasswordManagerEnabled = false;
      PasswordLeakDetectionEnabled = false;
      PasswordSharingEnabled = false;
      PasswordManagerPasskeysEnabled = false;
    }
    // lib.optionalAttrs cfg.disableAutofill {
      AutofillAddressEnabled = false;
      AutofillCreditCardEnabled = false;
    }
    // lib.optionalAttrs (chromiumExtensionSettings != { }) {
      ExtensionSettings = chromiumExtensionSettings;
    }
    // lib.optionalAttrs (chromiumManagedStorage != { }) {
      "3rdparty".extensions = chromiumManagedStorage;
    };

  # ── Firefox ─────────────────────────────────────────────────────────────────
  firefoxExtensionSettings = lib.recursiveUpdate (lib.optionalAttrs cfg.bitwarden.enable {
    ${cfg.bitwarden.firefoxId} = {
      installation_mode = "force_installed";
      install_url = cfg.bitwarden.firefoxInstallUrl;
    }
    // lib.optionalAttrs cfg.bitwarden.pinToolbar {
      default_area = "navbar";
    };
  }) cfg.firefox.extensions;

  firefoxManagedStorage = lib.recursiveUpdate (lib.optionalAttrs cfg.bitwarden.enable {
    ${cfg.bitwarden.firefoxId} = {
      environment.base = cfg.bitwarden.baseUrl;
    };
  }) cfg.firefox.managedStorage;

  firefoxPreferences =
    (lib.optionalAttrs cfg.disablePasswordManager {
      "signon.rememberSignons" = locked false;
      "signon.autofillForms" = locked false;
      "signon.generation.enabled" = locked false;
      "signon.management.page.breach-alerts.enabled" = locked false;
      "signon.firefoxRelay.feature" = locked "disabled";
    })
    // lib.mapAttrs (_: locked) cfg.firefox.lockedPreferences;

  firefoxPolicies =
    cfg.firefox.extraPolicies
    // lib.optionalAttrs cfg.disablePasswordManager {
      PasswordManagerEnabled = false;
      OfferToSaveLogins = false;
      DisableMasterPasswordCreation = true;
    }
    // lib.optionalAttrs cfg.disableAutofill {
      AutofillAddressEnabled = false;
      AutofillCreditCardEnabled = false;
    }
    // lib.optionalAttrs (firefoxPreferences != { }) {
      Preferences = firefoxPreferences;
    }
    // lib.optionalAttrs (firefoxExtensionSettings != { }) {
      ExtensionSettings = firefoxExtensionSettings;
    }
    // lib.optionalAttrs (firefoxManagedStorage != { }) {
      "3rdparty".Extensions = firefoxManagedStorage;
    };
in
{
  options.nixdesktop.browserPolicies = {
    enable = lib.mkEnableOption "managed Chromium and Firefox system-wide policy files";

    disablePasswordManager = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Disable and lock built-in password managers in enabled browsers.";
    };

    disableAutofill = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Disable and lock built-in address and credit-card autofill in enabled browsers.";
    };

    bitwarden = {
      enable = lib.mkEnableOption "force-install the Bitwarden extension with managed vault URL";

      baseUrl = lib.mkOption {
        type = lib.types.str;
        example = "https://vault.example.com";
        description = "Vault base URL written to the Bitwarden extension's managed storage (no default).";
      };

      pinToolbar = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Force-pin the Bitwarden extension to the browser toolbar/navbar.";
      };

      chromiumId = lib.mkOption {
        type = lib.types.str;
        default = "nngceckbapebfimnlniiiahkandclblb";
        description = "Chrome Web Store extension ID for Bitwarden.";
      };

      firefoxId = lib.mkOption {
        type = lib.types.str;
        default = "{446900e4-71c2-419f-a6a7-df9c091e268b}";
        description = "Mozilla Gecko extension ID for Bitwarden.";
      };

      chromiumUpdateUrl = lib.mkOption {
        type = lib.types.str;
        default = "https://clients2.google.com/service/update2/crx";
        description = "Update URL for Chromium ExtensionSettings.";
      };

      firefoxInstallUrl = lib.mkOption {
        type = lib.types.str;
        default = "https://addons.mozilla.org/firefox/downloads/latest/bitwarden-password-manager/latest.xpi";
        description = "Install URL for Firefox ExtensionSettings.";
      };
    };

    chromium = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Write /etc/chromium/policies/managed/<fileName>.";
      };

      fileName = lib.mkOption {
        type = lib.types.str;
        default = "10-nixdesktop-policy.json";
        description = "Filename written under /etc/chromium/policies/managed/.";
      };

      extensions = lib.mkOption {
        type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
        default = { };
        description = "Extra Chromium ExtensionSettings entries keyed by extension ID.";
      };

      managedStorage = lib.mkOption {
        type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
        default = { };
        description = "Extra Chromium 3rdparty.extensions managed-storage entries keyed by extension ID.";
      };

      extraPolicies = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = { };
        description = "Additional top-level Chromium managed policy keys.";
      };
    };

    firefox = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Write /etc/firefox/policies/policies.json.";
      };

      lockedPreferences = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.oneOf [
            lib.types.bool
            lib.types.int
            lib.types.str
          ]
        );
        default = { };
        description = "Additional Firefox Preferences rendered as { Value = v; Status = \"locked\"; }.";
      };

      extensions = lib.mkOption {
        type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
        default = { };
        description = "Extra Firefox ExtensionSettings entries keyed by Gecko ID.";
      };

      managedStorage = lib.mkOption {
        type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
        default = { };
        description = "Extra Firefox 3rdparty.Extensions managed-storage entries keyed by Gecko ID.";
      };

      extraPolicies = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = { };
        description = "Additional keys merged into Firefox's policies object.";
      };
    };
  };

  # Laziness guard: every reference to `cfg.bitwarden.baseUrl` sits behind
  # `lib.optionalAttrs cfg.bitwarden.enable` (or the `!cfg.bitwarden.enable ||`
  # short-circuit in the assertions), so disabling Bitwarden — or the module
  # itself — never forces the deliberately un-defaulted `baseUrl` option.
  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = !cfg.chromium.enable || lib.hasSuffix ".json" cfg.chromium.fileName;
            message = "nixdesktop.browserPolicies.chromium.fileName must end in .json.";
          }
          {
            assertion =
              !cfg.bitwarden.enable
              || lib.hasPrefix "https://" cfg.bitwarden.baseUrl
              || lib.hasPrefix "http://" cfg.bitwarden.baseUrl;
            message = "nixdesktop.browserPolicies.bitwarden.baseUrl must start with https:// or http://.";
          }
        ];
      }
      (lib.mkIf cfg.chromium.enable {
        environment.etc."chromium/policies/managed/${cfg.chromium.fileName}" = {
          mode = "0644";
          text = builtins.toJSON chromiumPolicy + "\n";
        };
      })
      (lib.mkIf cfg.firefox.enable {
        environment.etc."firefox/policies/policies.json" = {
          mode = "0644";
          text = builtins.toJSON { policies = firefoxPolicies; } + "\n";
        };
      })
    ]
  );
}
