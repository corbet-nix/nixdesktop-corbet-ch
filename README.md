# nixdesktop

`nixdesktop` is the compositor-neutral desktop policy and shared-component layer for a
declarative Wayland desktop. It declares which shared roles a session wants filled (a bar, a file
manager, a polkit agent, a notification daemon, and so on), provides the systemd session instance
and launcher modules that turn a declaration into a running unit, and ships home-manager modules
for the components that are the same regardless of which compositor is running. It does not ship
a compositor, a desktop shell, or a package set: the compositor's own configuration comes from a
sibling integration repo (for example nixciri for ciri, nixscroll for scroll, or any future repo
that speaks the same contracts), and a platform backend resolves the declared roles into packages
for the platform it targets.

The flake itself generates configuration, declares roles, and declares identity and geometry. All
of that is pure Nix. The flake takes no compositor, no desktop shell, and no package set as an
input.

## Flake outputs

| Output | Contents |
|---|---|
| `nixosModules.default`, `nixosModules.desktop` | `profiles/desktop.nix` — the shared role policy |
| `nixosModules.desktops` | `modules/desktops.nix` — the per-machine identity-accent registry |
| `nixosModules.session` | `modules/session.nix` — session instances |
| `nixosModules.launcher` | `modules/launcher.nix` — session units, NixOS plane |
| `nixosModules.backend` | `modules/nixos-backend.nix` — resolves roles to NixOS options and packages |
| `nixosModules.oo7Credential` | `modules/oo7-credential.nix` — system-level credential provisioning |
| `nixosModules.oo7KeyringBootstrap` | `modules/oo7-keyring-bootstrap.nix` — NixOS-only keyring-file bootstrap |
| `nixosModules.browserPolicies` | `modules/browser-policies.nix` — managed Chromium/Firefox policy files |
| `nixosModules.deskDdc` | `modules/desk-ddc.nix` — NixOS host-side DDC/CI `i2c-dev` access for the desk suite (`nixdesktop.desk.ddcAccess`) |
| `systemManagerModules.default`, `systemManagerModules.desktop` | `profiles/desktop.nix` |
| `systemManagerModules.desktops` | `modules/desktops.nix` |
| `systemManagerModules.session` | `modules/session.nix` |
| `systemManagerModules.launcher` | `modules/launcher.nix`, system-manager plane |
| `systemManagerModules.themingEnvironment` | `modules/theming-environment.nix` — system-manager half of the Qt platform-theme fix |
| `systemManagerModules.oo7Credential` | `modules/oo7-credential.nix` |
| `systemManagerModules.oo7Memlock` | `modules/oo7-memlock.nix` — system-manager user-manager memlock ceiling |
| `systemManagerModules.browserPolicies` | `modules/browser-policies.nix` — managed Chromium/Firefox policy files |
| `homeManagerModules.desktops` | `modules/desktops.nix` |
| `homeManagerModules.session` | `home/session.nix` — session components as systemd user services |
| `homeManagerModules.desk`, `homeManagerModules.deskUser` | `home/desk.nix` / `home/desk-user.nix` — the desk suite (cddc, ckvm, cwhr, kioskd) |
| `homeManagerModules.cbar` | `home/cbar.nix` — `programs.cbar`: the cbar panel's configuration, style, launcher, scripts and optional user service |
| `homeManagerModules.waybar`, `.mako`, `.ironbar`, `.swaync`, `.swaylock`, `.nwgDock`, `.eww`, `.foot`, `.thunar`, `.noctalia`, `.startup` | the corresponding `home/*.nix` module |
| `homeManagerModules.compositorFollow` | `home/compositor-follow.nix` — binds named user services to a compositor's session target (`nixdesktop.session.followCompositor`) |
| `homeManagerModules.firefoxUserJs` | `home/firefox-user-js.nix` — maintains a marker-delimited `user.js` preference block in the default Firefox profile (`nixdesktop.firefox.userJs`) |
| `packages.x86_64-linux.cddc`, `.ckvm`, `.cwhr` | `pkgs/desk/default.nix` — the desk suite's released static binaries, fetched by version and checksum; nothing is compiled here |
| `packages.x86_64-linux.cbar` | `pkgs/cbar/default.nix` — the cbar panel's released glibc executables (`cbard`, `cbar`), fetched by version and checksum and fitted to the store with autoPatchelf; nothing is compiled here |
| `checks.<system>.<name>` | evaluation and rendering checks, listed below |
| `formatter.<system>` | `nixfmt-rfc-style` |

There is no `lib` output. There is no `homeManagerModules.default`: each
home-manager module is an independent, separately opt-in component.

The option tables below use `—` for an option with no default (it must be supplied by the
consumer) and `computed` for a read-only, derived option.

## Policy: `nixdesktop.desktop`

Declared by `profiles/desktop.nix`. This module installs nothing and names no package; it
publishes the read-only `nixdesktop.want` attrset that a platform backend consumes.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.desktop.enable` | bool | `false` | Enable the desktop policy profile. |
| `nixdesktop.desktop.compositor` | str (free-form) | — | Name of the compositor this policy is for; recorded, not installed. |
| `nixdesktop.desktop.bar` | null or enum `waybar`, `ironbar`, `eww`, `noctalia` | `"waybar"` | Status-bar role. |
| `nixdesktop.desktop.notifications` | null or enum `mako`, `swaync` | `"mako"` | Notification-daemon role. |
| `nixdesktop.desktop.fileManager` | null or str (free-form) | `"thunar"` | File-manager role. |
| `nixdesktop.desktop.polkitAgent` | null or enum `soteria`, `polkit-kde-agent`, `lxqt-policykit` | `"soteria"` | Polkit authentication-agent role. |
| `nixdesktop.desktop.keyring` | null or enum `gnome-keyring`, `kwallet`, `oo7` | `"gnome-keyring"` | Secret-service provider role. |
| `nixdesktop.desktop.launcher` | null or str (free-form) | `"fuzzel"` | Application-launcher role. |
| `nixdesktop.desktop.terminal` | null or str (free-form) | `"foot"` | Terminal role. |
| `nixdesktop.desktop.osd` | null or enum `swayosd` | `null` | On-screen-display role. |
| `nixdesktop.desktop.brightness` | null or enum `brightnessctl` | `null` | Panel-backlight-setter role. |
| `nixdesktop.desktop.input` | null or enum `keyd` | `null` | Keyboard-remapping daemon role. |
| `nixdesktop.desktop.screenshots` | bool | `true` | Install a region-capture toolchain. |
| `nixdesktop.desktop.xwayland` | bool | `true` | Install X11 application support. |
| `nixdesktop.desktop.clipboardHistory` | bool | `true` | Install clipboard-history tooling. |
| `nixdesktop.desktop.idleAndLock` | bool | `true` | Install the idle daemon and screen locker. |
| `nixdesktop.desktop.portals` | bool | `true` | Install desktop portal backends. |
| `nixdesktop.desktop.fileManagerExtras` | bool | `false` | Install taste-level file-manager add-ons. |
| `nixdesktop.desktop.gvfsBackends` | bool | `false` | Install network and device gvfs backends (a no-op on NixOS). |
| `nixdesktop.desktop.theming` | bool | `false` | Install GTK/Qt appearance tooling. |
| `nixdesktop.desktop.iconThemes` | list of str | `[]` | Icon-theme packages to install. |
| `nixdesktop.desktop.wallpapers` | list of str | `[]` | Wallpaper-image packages to install. |
| `nixdesktop.desktop.syntheticTyping` | bool | `false` | Install a `virtual-keyboard-v1` text-injection tool. |
| `nixdesktop.desktop.inputAutomation` | bool | `false` | Install a `uinput` input-automation tool. |
| `nixdesktop.desktop.browsers` | bool | `false` | Install Firefox and Chromium. |
| `nixdesktop.desktop.appIndicators` | bool | `false` | Install both application-indicator libraries. |
| `nixdesktop.desktop.duplicateFinder` | bool | `false` | Install a graphical duplicate finder. |
| `nixdesktop.desktop.extraComponents` | list of str | `[]` | Additional role names passed to the backend verbatim. |
| `nixdesktop.want` | attrs | computed (read-only) | The resolved role set a backend consumes. |

## Identity registry: `nixdesktop.desktops`

Declared by `modules/desktops.nix`; exported on the NixOS, system-manager and home-manager planes.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.desktops` | attrs of submodule | `{}` | Every machine in the estate that runs a graphical session, keyed by a short name. |
| `nixdesktop.desktops.<name>.accent` | str matching `#[0-9a-fA-F]{6}` | — | The machine's identity colour; must be unique across the registry. |
| `nixdesktop.desktops.<name>.addresses` | list of str | `[]` | Addresses where this machine can be reached, most-preferred first. |
| `nixdesktop.desktops.<name>.description` | null or str | `null` | Optional human note about the machine. |

Duplicate accent colours are an assertion failure.

## Session instances: `nixdesktop.sessions`

Declared by `modules/session.nix`; exported as `nixosModules.session` and
`systemManagerModules.session`. Sessions are an attrset, not a singleton.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.sessions` | attrs of submodule | `{}` | Every desktop session on this host, keyed by a short name. |
| `nixdesktop.sessions.<name>.enable` | bool | `true` | Instantiate this session. |
| `nixdesktop.sessions.<name>.compositor` | str (free-form) | — | Compositor that runs this session. |
| `nixdesktop.sessions.<name>.user` | str | — | POSIX user name the session runs as. |
| `nixdesktop.sessions.<name>.delivery` | enum `seated`, `headless` | — | How the session reaches a human. |
| `nixdesktop.sessions.<name>.seat` | str | `"seat0"` | logind seat (meaningless when headless). |
| `nixdesktop.sessions.<name>.vt` | null or positive int | `null` | Virtual terminal for a seated session; null for a seat with no VT. |
| `nixdesktop.sessions.<name>.maskVtGetty` | bool | `true` | Mask `getty@` and `autovt@` on the session's VT. |
| `nixdesktop.sessions.<name>.seatdVtBound` | bool | computed (read-only) | `vt != null`. |
| `nixdesktop.sessions.<name>.requiredGroups` | list of str | computed (read-only) | Groups needed on a VT-less seated session. |
| `nixdesktop.sessions.<name>.environment` | null or str | `null` | `nixhost.environments.<name>` supplying the device claim. |
| `nixdesktop.sessions.<name>.layout` | null or str | `null` | `nixdisplay.layouts.<name>` this session expects. |
| `nixdesktop.sessions.<name>.virtualOutputs` | list of submodule | `[]` | Outputs with no physical panel behind them. |
| `nixdesktop.sessions.<name>.virtualOutputs.<n>.width` | positive int | — | Pixel width of this virtual output. |
| `nixdesktop.sessions.<name>.virtualOutputs.<n>.height` | positive int | — | Pixel height of this virtual output. |
| `nixdesktop.sessions.<name>.renderer` | enum `auto`, `hardware`, `software` | `"auto"` | Compositor-neutral renderer intent. |
| `nixdesktop.sessions.<name>.stopUserSessionFirst` | bool | `false` | Stop the user session before the seated unit stops. |
| `nixdesktop.sessions.<name>.extraEnvironment` | attrs of str | `{}` | Extra environment variables for the session unit. |
| `nixdesktop.sessions.<name>.permittedDevices` | list of str | computed (read-only) | Device names this session may use, primary first. |
| `nixdesktop.sessions.<name>.permittedDevicePaths` | list of str | `[]` | Additional device paths for the seated unit's `DeviceAllow=`. |
| `nixdesktop.sessions.<name>.deniedDevices` | list of str | computed (read-only) | Complement of the permitted set over the full GPU inventory. |

The module asserts that a headless session sets `renderer = "software"`, declares no VT, that a
seated session permits at least one device, that at most one enabled seated session claims each
seat, and that a user name is not empty.

## Launcher: `nixdesktop.launcher`

Declared by `modules/launcher.nix`; exported as `nixosModules.launcher` and
`systemManagerModules.launcher`. It turns a session instance into a systemd unit.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.launcher.compositors` | attrs of submodule | `{}` | Compositor launch descriptors supplied by integration products. |
| `nixdesktop.launcher.compositors.<name>.package` | null or package | `null` | Package providing the compositor binary. |
| `nixdesktop.launcher.compositors.<name>.command` | null or str | `null` | Argv used to launch the compositor. |
| `nixdesktop.launcher.compositors.<name>.deviceEnvironment` | null or list of str | `null` | Environment variables that receive the permitted card paths. |
| `nixdesktop.launcher.compositors.<name>.rendererEnvironment` | null or attrs of attrs of str | `null` | Mapping from renderer intent to compositor environment variables. |
| `nixdesktop.launcher.compositors.<name>.headlessEnvironment` | null or attrs of str | `null` | Compositor-specific environment for a headless launch. |
| `nixdesktop.launcher.compositors.<name>.supportsHeadless` | null or bool | `null` | Whether this compositor can run headless. |
| `nixdesktop.launcher.compositors.<name>.supportsVirtualOutputs` | null or bool | `null` | Whether this compositor can create virtual outputs. |
| `nixdesktop.launcher.compositors.<name>.supportsNotify` | null or bool | `null` | Whether the compositor itself calls `sd_notify(READY=1)`. |
| `nixdesktop.launcher.compositors.<name>.currentDesktop` | null or str | `null` | Value for `XDG_CURRENT_DESKTOP`; null falls back to the descriptor name. |
| `nixdesktop.launcher.deviceFence` | attrs of attrs | computed (read-only) | The enforced `DevicePolicy=`/`DeviceAllow=` pair per seated session. |

The module asserts that every enabled session names a declared compositor and that the
compositor's command resolves to an executable.

## NixOS backend: `nixdesktop.nixosBackend`

Declared by `modules/nixos-backend.nix`; exported as `nixosModules.backend`. It reads
`nixdesktop.want` and writes packages and real NixOS options.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.nixosBackend.enable` | bool | `false` | Resolve the declared roles into NixOS packages and options. |
| `nixdesktop.nixosBackend.extraPackages` | list of package | `[]` | Host-specific packages appended verbatim. |

## oo7 credential provisioning: `nixdesktop.oo7.credential`

Declared by `modules/oo7-credential.nix`; exported as `nixosModules.oo7Credential` and
`systemManagerModules.oo7Credential`.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.oo7.credential.enable` | bool | `false` | Provision the encrypted credential as a root-run oneshot. |
| `nixdesktop.oo7.credential.user` | str | — | Account whose user manager later imports the credential. |
| `nixdesktop.oo7.credential.path` | str | — | Path of the user-scoped encrypted credential blob. |
| `nixdesktop.oo7.credential.name` | str | `"oo7.keyring-encryption-password"` | Credential ID. |
| `nixdesktop.oo7.credential.renderedScript` | str | computed (read-only) | The provisioning script text. |

## oo7 keyring bootstrap: `nixdesktop.oo7.keyringBootstrap`

Declared by `modules/oo7-keyring-bootstrap.nix`; exported only as
`nixosModules.oo7KeyringBootstrap`.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.oo7.keyringBootstrap.enable` | bool | `false` | Create the login keyring file once, before the daemon starts. |
| `nixdesktop.oo7.keyringBootstrap.keyringPath` | str | — | Keyring file to create if it does not exist. |
| `nixdesktop.oo7.keyringBootstrap.oo7CliCommand` | str | — | `oo7-cli` invocation. |
| `nixdesktop.oo7.keyringBootstrap.credentialName` | str | `"oo7.keyring-encryption-password"` | Credential ID to read. |
| `nixdesktop.oo7.keyringBootstrap.credentialPath` | str | — | Path of the encrypted credential blob. |
| `nixdesktop.oo7.keyringBootstrap.daemonServiceName` | str | `"oo7-daemon"` | Bare name of the user unit to precede. |
| `nixdesktop.oo7.keyringBootstrap.renderedScript` | str | computed (read-only) | The bootstrap script text. |

## oo7 user-manager memlock ceiling: `nixdesktop.oo7.memlock`

Declared by `modules/oo7-memlock.nix`; exported only as `systemManagerModules.oo7Memlock`.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.oo7.memlock.enable` | bool | `false` | Raise the `user@.service` memlock ceiling while preserving ordinary child defaults. |
| `nixdesktop.oo7.memlock.user` | str | — | User whose live `user@<uid>.service` manager is converged during activation. |
| `nixdesktop.oo7.memlock.expectedUid` | null or positive int | `null` | Optional expected UID; when set, orders the oneshot after `user@<uid>.service` and fails on mismatch. |
| `nixdesktop.oo7.memlock.defaultLimit` | str | `"8M"` | `DefaultLimitMEMLOCK` for ordinary user services. |
| `nixdesktop.oo7.memlock.dropInName` | str | `"40-nixdesktop-oo7-memlock.conf"` | Drop-in filename under both drop-in directories. |
| `nixdesktop.oo7.memlock.renderedScript` | str | computed (read-only) | The live-manager convergence script text. |

## Browser policies: `nixdesktop.browserPolicies`

Declared by `modules/browser-policies.nix`; exported as `nixosModules.browserPolicies` and
`systemManagerModules.browserPolicies`. Renders the managed (enterprise) policy files both
browsers read system-wide — Chromium's `/etc/chromium/policies/managed/<fileName>` and
Firefox's `/etc/firefox/policies/policies.json` — through `environment.etc` on both planes.
The vault URL has no default: a host that force-installs the extension supplies its own.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.browserPolicies.enable` | bool | `false` | Write the managed policy files. |
| `nixdesktop.browserPolicies.disablePasswordManager` | bool | `false` | Disable and lock the built-in password managers. |
| `nixdesktop.browserPolicies.disableAutofill` | bool | `false` | Disable and lock built-in address/credit-card autofill. |
| `nixdesktop.browserPolicies.bitwarden.enable` | bool | `false` | Force-install the Bitwarden extension with managed vault URL. |
| `nixdesktop.browserPolicies.bitwarden.baseUrl` | str | — | Vault base URL written to the extension's managed storage. |
| `nixdesktop.browserPolicies.bitwarden.pinToolbar` | bool | `true` | Force-pin the extension to the toolbar/navbar. |
| `nixdesktop.browserPolicies.bitwarden.chromiumId` | str | `"nngceckbapebfimnlniiiahkandclblb"` | Chrome Web Store extension ID for Bitwarden. |
| `nixdesktop.browserPolicies.bitwarden.firefoxId` | str | `"{446900e4-71c2-419f-a6a7-df9c091e268b}"` | Mozilla Gecko extension ID for Bitwarden. |
| `nixdesktop.browserPolicies.bitwarden.chromiumUpdateUrl` | str | `"https://clients2.google.com/service/update2/crx"` | Update URL for Chromium `ExtensionSettings`. |
| `nixdesktop.browserPolicies.bitwarden.firefoxInstallUrl` | str | `"https://addons.mozilla.org/firefox/downloads/latest/bitwarden-password-manager/latest.xpi"` | Install URL for Firefox `ExtensionSettings`. |
| `nixdesktop.browserPolicies.chromium.enable` | bool | `true` | Write `/etc/chromium/policies/managed/<fileName>`. |
| `nixdesktop.browserPolicies.chromium.fileName` | str | `"10-nixdesktop-policy.json"` | Filename under `/etc/chromium/policies/managed/`. |
| `nixdesktop.browserPolicies.chromium.extensions` | attrs of attrs | `{}` | Extra Chromium `ExtensionSettings` entries by extension ID. |
| `nixdesktop.browserPolicies.chromium.managedStorage` | attrs of attrs | `{}` | Extra Chromium 3rdparty managed-storage entries by extension ID. |
| `nixdesktop.browserPolicies.chromium.extraPolicies` | attrs | `{}` | Additional top-level Chromium managed policy keys. |
| `nixdesktop.browserPolicies.firefox.enable` | bool | `true` | Write `/etc/firefox/policies/policies.json`. |
| `nixdesktop.browserPolicies.firefox.lockedPreferences` | attrs of (bool, int or str) | `{}` | Extra Firefox preferences rendered as locked `{ Value; Status; }`. |
| `nixdesktop.browserPolicies.firefox.extensions` | attrs of attrs | `{}` | Extra Firefox `ExtensionSettings` entries by Gecko ID. |
| `nixdesktop.browserPolicies.firefox.managedStorage` | attrs of attrs | `{}` | Extra Firefox 3rdparty managed-storage entries by Gecko ID. |
| `nixdesktop.browserPolicies.firefox.extraPolicies` | attrs | `{}` | Additional keys merged into Firefox's policies object. |

The module asserts that the Chromium filename ends in `.json` and that an enabled Bitwarden
vault URL starts with `http://` or `https://`. Browser sync is never touched: no
`SyncDisabled` and no `DisableFirefoxAccounts` is written.

## Session components: `nixdesktop.session`

Declared by `home/session.nix`; exported as `homeManagerModules.session`. The generic `services`
attrset is the mechanism; the named groups below populate it with convenience entries.

### Generic services

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.session.enable` | bool | `false` | Emit the session components as systemd user services. |
| `nixdesktop.session.services` | attrs of submodule | `{}` | Arbitrary named session components. |
| `nixdesktop.session.services.<name>.enable` | bool | `true` | Emit this component. |
| `nixdesktop.session.services.<name>.command` | str | — | Command to run (argv line, or a shell line when `runShell` is true). |
| `nixdesktop.session.services.<name>.runShell` | bool | `false` | Wrap `command` as `sh -c '<command>'`. |
| `nixdesktop.session.services.<name>.description` | str | `"nixdesktop session component: <name>"` | Unit description. |
| `nixdesktop.session.services.<name>.serviceType` | enum `simple`, `exec`, `forking`, `oneshot`, `dbus`, `notify`, `notify-reload`, `idle` | `"simple"` | systemd `Type=`. |
| `nixdesktop.session.services.<name>.restart` | enum `no`, `on-success`, `on-failure`, `on-abnormal`, `on-watchdog`, `on-abort`, `always` | `"on-failure"` | systemd `Restart=`. |
| `nixdesktop.session.services.<name>.restartIfChanged` | null or bool | `null` | Home Manager sd-switch `X-RestartIfChanged=` policy. |
| `nixdesktop.session.services.<name>.restartSec` | null or unsigned int | `2` | systemd `RestartSec=`, in seconds. |
| `nixdesktop.session.services.<name>.startLimitBurst` | null or unsigned int | `10` | systemd `StartLimitBurst=`. |
| `nixdesktop.session.services.<name>.startLimitIntervalSec` | null or unsigned int | `60` | systemd `StartLimitIntervalSec=`, in seconds. |
| `nixdesktop.session.services.<name>.notifyAccess` | null or enum `main`, `exec`, `all`, `none` | `null` | systemd `NotifyAccess=`. |
| `nixdesktop.session.services.<name>.remainAfterExit` | bool | `false` | systemd `RemainAfterExit=`. |
| `nixdesktop.session.services.<name>.conditionPathExists` | null or str | `null` | systemd `ConditionPathExists=`; a leading `!` negates. |
| `nixdesktop.session.services.<name>.partOf` | list of str | `[ "graphical-session.target" ]` | Units this one stops and restarts with. |
| `nixdesktop.session.services.<name>.after` | list of str | `[ "graphical-session.target" ]` | Units this one starts after. |
| `nixdesktop.session.services.<name>.requires` | list of str | `[]` | Hard dependencies. |
| `nixdesktop.session.services.<name>.before` | list of str | `[]` | Units this one starts before. |
| `nixdesktop.session.services.<name>.bindsTo` | list of str | `[]` | systemd `BindsTo=`. |
| `nixdesktop.session.services.<name>.wantedBy` | list of str | `[ "graphical-session.target" ]` | Targets that pull this unit in. |
| `nixdesktop.session.services.<name>.environment` | attrs of str | `{}` | Extra environment variables. |
| `nixdesktop.session.services.<name>.unsetEnvironment` | list of str | `[]` | Variables removed from the inherited environment. |
| `nixdesktop.session.services.<name>.loadCredentialEncrypted` | attrs of str | `{}` | systemd `LoadCredentialEncrypted=` entries. |

### Named components

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.session.bar.enable` | bool | `false` | Run a status bar as a user service. |
| `nixdesktop.session.bar.command` | str | `"waybar"` | Status-bar command. |
| `nixdesktop.session.notifications.enable` | bool | `false` | Run a notification daemon as a user service. |
| `nixdesktop.session.notifications.command` | str | `"mako"` | Notification-daemon command. |
| `nixdesktop.session.osd.enable` | bool | `false` | Run an OSD server as a user service. |
| `nixdesktop.session.osd.command` | str | `"swayosd-server"` | OSD server command. |
| `nixdesktop.session.patchbay.enable` | bool | `false` | Run a PipeWire patchbay as a user service. |
| `nixdesktop.session.patchbay.command` | str | — | Patchbay invocation. |
| `nixdesktop.session.patchbay.trayHostAvailable` | bool | — | Whether a StatusNotifierHost exists in the session. |
| `nixdesktop.session.readinessBridge.enable` | bool | `false` | Run the compositor readiness bridge. |
| `nixdesktop.session.readinessBridge.serviceName` | str | — | User-service name the launcher starts. |
| `nixdesktop.session.readinessBridge.socketEnvironment` | str | — | Environment variable naming the compositor IPC socket. |
| `nixdesktop.session.clipboardHistory.enable` | bool | `false` | Run the two cliphist watcher services. |
| `nixdesktop.session.clipboardHistory.textCommand` | str | `"wl-paste --type text --watch cliphist store"` | Text-watcher invocation. |
| `nixdesktop.session.clipboardHistory.imageCommand` | str | `"wl-paste --type image --watch cliphist store"` | Image-watcher invocation. |
| `nixdesktop.session.idleAndLock.enable` | bool | `false` | Run the idle/lock daemon. |
| `nixdesktop.session.idleAndLock.lockAfterSeconds` | null or positive int | `300` | Seconds of inactivity before locking. |
| `nixdesktop.session.idleAndLock.lockAtStart` | bool | `false` | Lock the session at start. |
| `nixdesktop.session.idleAndLock.lockAtStartCommandMode` | enum `foreground`, `daemonizing` | `"daemonizing"` | Process contract of the lock command at start. |
| `nixdesktop.session.idleAndLock.suspendAfterSeconds` | null or positive int | `600` | Seconds of inactivity before suspending. |
| `nixdesktop.session.idleAndLock.lockCommand` | str | `"swaylock"` | Screen-locker command name. |
| `nixdesktop.session.idleAndLock.command` | null or str | `null` | Verbatim idle-daemon invocation; null assembles swayidle. |
| `nixdesktop.session.polkitAgent.enable` | bool | `false` | Run a polkit authentication agent. |
| `nixdesktop.session.polkitAgent.command` | str | — | Polkit agent invocation. |
| `nixdesktop.session.polkitAgent.environment` | attrs of str | `{ GSK_RENDERER = "cairo"; }` | Environment for the agent process. |
| `nixdesktop.session.keyring.enable` | bool | `false` | Run a secret-service provider. |
| `nixdesktop.session.keyring.command` | null or str | `null` | Verbatim keyring-daemon invocation (escape hatch). |
| `nixdesktop.session.keyring.oo7.enable` | bool | `false` | Use oo7 as the provider. |
| `nixdesktop.session.keyring.oo7.command` | str | — | `oo7-daemon` invocation. |
| `nixdesktop.session.keyring.oo7.renderDaemon` | bool | `true` | Whether this module renders the oo7 daemon unit itself. |
| `nixdesktop.session.keyring.oo7.credential.enable` | bool | `false` | Load the encrypted unlock credential into the daemon unit. |
| `nixdesktop.session.keyring.oo7.credential.name` | str | `"oo7.keyring-encryption-password"` | Credential ID. |
| `nixdesktop.session.keyring.oo7.credential.path` | null or str | `null` | Path of the encrypted credential blob. |
| `nixdesktop.session.keyring.oo7.credential.bootstrap.enable` | bool | `false` | Run the first-keyring bootstrap step. |
| `nixdesktop.session.keyring.oo7.credential.bootstrap.keyringPath` | str | — | Keyring file to create if absent. |
| `nixdesktop.session.keyring.oo7.credential.bootstrap.oo7CliCommand` | str | — | `oo7-cli` invocation. |
| `nixdesktop.session.keyring.oo7.credential.bootstrap.daemonServiceName` | str | `"keyring"` | Bare name of the daemon unit to precede. |
| `nixdesktop.session.keyring.oo7.credential.bootstrap.daemonTarget` | str | `"graphical-session.target"` | Target shared with the daemon unit. |
| `nixdesktop.session.keyring.gnomeKeyring.enable` | bool | `false` | Use gnome-keyring-daemon as the provider. |
| `nixdesktop.session.keyring.gnomeKeyring.command` | str | `"gnome-keyring-daemon --start --components=secrets"` | gnome-keyring-daemon invocation. |

The module asserts that at most one keyring provider is enabled, that a credential bootstrap has
the credential and provider it needs, and that an ordering cycle between session units does not
exist.

### Compositor follow: `nixdesktop.session.followCompositor`

Declared by `home/compositor-follow.nix`; exported as `homeManagerModules.compositorFollow` and
imported by `home/session.nix`, so a `homeManagerModules.session` consumer gets it automatically
while it emits nothing until a service is actually named. It binds named user services to a
compositor's own session target, so restarting that target stops and restarts them with the
compositor instance.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.session.followCompositor.target` | null or str | `null` | User systemd target restarted with the compositor instance (must be declared in `systemd.user.targets`). |
| `nixdesktop.session.followCompositor.ordered` | list of str | `[]` | User services (bare names without `.service`) bound to the target with `PartOf=`, `After=` and `WantedBy=`. |
| `nixdesktop.session.followCompositor.unordered` | list of str | `[]` | User services bound with `PartOf=` and `WantedBy=` only, for units that omit `After=graphical-session.target` so adding `After=` the target would close an ordering cycle. |

## Desk suite: `nixdesktop.desk`

Declared by `home/desk-common.nix`, shared by `home/desk.nix` (`homeManagerModules.desk`, a
compositor-session sink) and `home/desk-user.nix` (`homeManagerModules.deskUser`, a
`default.target` user-service sink). Import exactly one of the two sinks.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.desk.cddc.enable` | bool | `false` | Run the cddc DDC/CI display sensor. |
| `nixdesktop.desk.cddc.package` | package | — | The cddc package (`packages.x86_64-linux.cddc` is the released binary). |
| `nixdesktop.desk.cddc.ddcutil` | str | `"ddcutil"` | ddcutil binary. |
| `nixdesktop.desk.cddc.udevadm` | str | `"udevadm"` | udevadm binary. |
| `nixdesktop.desk.cddc.displays` | list of submodule | `[]` | Displays to watch. |
| `nixdesktop.desk.cddc.displays.<n>.id` | str | — | Name on the bus and in the journal. |
| `nixdesktop.desk.cddc.displays.<n>.ddcModel` | str | — | ddcutil `--model` selector. |
| `nixdesktop.desk.cddc.displays.<n>.ddcSerial` | str | — | ddcutil `--sn` selector. |
| `nixdesktop.desk.cddc.displays.<n>.usbTriggers` | list of str | `[]` | USB IDs whose add/remove triggers a read. |
| `nixdesktop.desk.cddc.configData` | attrs | computed (internal) | The configuration as data. |
| `nixdesktop.desk.ckvm.enable` | bool | `false` | Run the ckvm device-ownership daemon. |
| `nixdesktop.desk.ckvm.package` | package | — | The ckvm package (`packages.x86_64-linux.ckvm` is the released binary). |
| `nixdesktop.desk.ckvm.scrollmsg` | str | `"scrollmsg"` | Compositor IPC client. |
| `nixdesktop.desk.ckvm.udevadm` | str | `"udevadm"` | udevadm binary. |
| `nixdesktop.desk.ckvm.stateDir` | str | `"$XDG_RUNTIME_DIR/ckvm"` | Directory for held-off markers. |
| `nixdesktop.desk.ckvm.dryRun` | bool | `false` | Log changes without making them. |
| `nixdesktop.desk.ckvm.deskSocket` | null or absolute path | `null` | Serve the desk socket at this path. |
| `nixdesktop.desk.ckvm.locations` | list of submodule | `[]` | Recognisable places, with a quorum and evidence. |
| `nixdesktop.desk.ckvm.locations.<n>.id` | str | — | Location name. |
| `nixdesktop.desk.ckvm.locations.<n>.need` | positive int | — | Number of evidence items that must match. |
| `nixdesktop.desk.ckvm.locations.<n>.evidence` | non-empty list of submodule | — | Recognition evidence. |
| `nixdesktop.desk.ckvm.locations.<n>.evidence.<m>.name` | str | — | Evidence name. |
| `nixdesktop.desk.ckvm.locations.<n>.evidence.<m>.usb` | list of str | `[]` | USB IDs that must be present. |
| `nixdesktop.desk.ckvm.locations.<n>.evidence.<m>.display` | null or str | `null` | Display identity that must be connected. |
| `nixdesktop.desk.ckvm.locations.<n>.evidence.<m>.ssid` | null or str | `null` | Wi-Fi SSID the machine must be on. |
| `nixdesktop.desk.ckvm.locations.<n>.evidence.<m>.gatewayMac` | null or str | `null` | Default gateway hardware address. |
| `nixdesktop.desk.ckvm.displays` | list of submodule | `[]` | Displays to decide for. |
| `nixdesktop.desk.ckvm.displays.<n>.id` | str | — | Name on the bus and in the journal. |
| `nixdesktop.desk.ckvm.displays.<n>.cddcDisplay` | str | the `id` value | cddc's id for the same display. |
| `nixdesktop.desk.ckvm.displays.<n>.output` | null or str | `null` | Compositor output identity; null publishes verdicts only. |
| `nixdesktop.desk.ckvm.displays.<n>.foreignInputs` | non-empty list of str | — | Monitor input codes meaning "another machine". |
| `nixdesktop.desk.ckvm.displays.<n>.dockUsb` | list of str | `[]` | USB IDs of the dock following the monitor's KVM. |
| `nixdesktop.desk.ckvm.configData` | attrs | computed (internal) | The configuration as data. |
| `nixdesktop.desk.cwhr.enable` | bool | `false` | Run the cwhr presence daemon. |
| `nixdesktop.desk.cwhr.package` | package | — | The cwhr package (`packages.x86_64-linux.cwhr` is the released binary). |
| `nixdesktop.desk.cwhr.deskSocket` | null or absolute path | `null` | ckvm desk socket to read. |
| `nixdesktop.desk.cwhr.clckControl` | null or absolute path | `null` | clck kioskd control socket. |
| `nixdesktop.desk.cwhr.device` | null or str | `null` | ckvm device id meaning "the KVM is here". |
| `nixdesktop.desk.kioskd.enable` | bool | `false` | Run the lock-less kiosk daemon. |
| `nixdesktop.desk.kioskd.package` | package | — | Package providing `bin/clck`. |
| `nixdesktop.desk.kioskFeed.enable` | bool | `false` | Run a cksk instance feeding kioskd's live socket. |
| `nixdesktop.desk.kioskFeed.package` | package | — | Package providing `bin/cksk`. |
| `nixdesktop.desk.kioskFeed.socket` | str | `"%t/clck-live.sock"` | kioskd live frame socket. |
| `nixdesktop.desk.units` | attrs of submodule | `{}` (internal) | The enabled tools' units as data; each entry has `command`, `description`, `after`, `environment`, `partOf`. |

### Host DDC/CI access — `nixdesktop.desk.ddcAccess`

Declared by `modules/desk-ddc.nix`; exported only as `nixosModules.deskDdc`. This is the NixOS
host-side companion to the user-plane desk suite: a tool such as cddc opens a display's DDC/CI bus
through `/dev/i2c-*`, which is root-owned by default, and this module grants one named user access
to named display DDC adapters only — by udev `ATTR{name}`, never by bus number, and never via the
broad `i2c` group. It enables `hardware.i2c` (group defaults to `root`, so no new login group is
created), writes one udev rule per declared adapter pattern, and adds an `i2c-dev-rules-trigger`
oneshot that re-applies the rules to already-created nodes after modules-load and udevd, restarted
whenever the rules change, so a live switch takes effect without a reboot.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.desk.ddcAccess.enable` | bool | `false` | Grant one user access to the declared display DDC/CI `i2c-dev` adapters. |
| `nixdesktop.desk.ddcAccess.owner` | str (example `"alice"`) | — | POSIX user granted ownership of the matching `i2c-dev` nodes. |
| `nixdesktop.desk.ddcAccess.group` | str | `"root"` | Group set on `hardware.i2c` and the matching nodes; root avoids creating or requiring a new login group. |
| `nixdesktop.desk.ddcAccess.mode` | str | `"0660"` | File mode applied to the matching `i2c-dev` nodes. |
| `nixdesktop.desk.ddcAccess.adapterNames` | list of str | `[]` | udev `ATTR{name}` patterns of the display DDC adapters to expose (never SMBus or SMU buses). At least one is required while enabled. |
| `nixdesktop.desk.ddcAccess.triggerOnSwitch` | bool | `true` | Run a oneshot `udevadm trigger` for subsystem `i2c-dev` after modules-load and udevd, restarted whenever udev rules change. |

## Component modules

### waybar — `nixdesktop.waybar`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.waybar.enable` | bool | `false` | Write waybar configuration. |
| `nixdesktop.waybar.settings` | attrs | `{}` | Top-level waybar config, serialised to JSON. |
| `nixdesktop.waybar.modules` | attrs | `{}` | Module definitions, serialised to `modules.json`. |
| `nixdesktop.waybar.style` | lines | `""` | Raw CSS for `style.css`. |

### mako — `nixdesktop.mako`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.mako.enable` | bool | `false` | Write mako configuration. |
| `nixdesktop.mako.settings` | attrs of null or (str, int or bool) | `{}` | mako config; null renders a bare flag. |

### ironbar — `nixdesktop.ironbar`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.ironbar.enable` | bool | `false` | Write ironbar configuration. |
| `nixdesktop.ironbar.settings` | TOML value | `{}` | The whole `config.toml`, serialised verbatim. |
| `nixdesktop.ironbar.style` | lines | `""` | Raw CSS for `style.css`; empty writes no file. |
| `nixdesktop.ironbar.scripts` | attrs of lines | `{}` | Executable helper scripts. |
| `nixdesktop.ironbar.assets` | attrs of lines | `{}` | Non-executable companion files. |
| `nixdesktop.ironbar.launcherSettings` | null or JSON value | `null` | Optional JSON for `cbar/launcher.json`; null writes no file. |
| `nixdesktop.ironbar.configDir` | str | computed (read-only) | Where this module puts its files. |
| `nixdesktop.ironbar.scriptsDir` | str | computed (read-only) | Where `scripts` land. |

### swaync — `nixdesktop.swaync`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.swaync.enable` | bool | `false` | Write SwayNotificationCenter configuration. |
| `nixdesktop.swaync.settings` | attrs | `{}` | The whole `config.json`, serialised verbatim. |
| `nixdesktop.swaync.style` | lines | `""` | Raw CSS for `style.css`; empty writes no file. |

### swaylock — `nixdesktop.swaylock`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.swaylock.enable` | bool | `false` | Write swaylock configuration. |
| `nixdesktop.swaylock.settings` | attrs of null or (str, int or bool) | `{}` | swaylock config; null renders a bare flag. |

### nwg-dock — `nixdesktop.nwgDock`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.nwgDock.enable` | bool | `false` | Write nwg-dock configuration and render its invocation. |
| `nixdesktop.nwgDock.package` | str | `"nwg-dock"` | Executable as it appears in the rendered command. |
| `nixdesktop.nwgDock.style` | lines | `""` | Raw CSS for `style.css`; empty writes no file. |
| `nixdesktop.nwgDock.icons` | attrs of lines | `{}` | Replacement SVG files. |
| `nixdesktop.nwgDock.iconSyncCommand` | str | computed (read-only) | Command that installs the replacement icons. |
| `nixdesktop.nwgDock.systemImageDir` | str | `"/usr/share/nwg-dock/images"` | Directory nwg-dock reads images from. |
| `nixdesktop.nwgDock.autohide` | bool | `true` | Render `-d` (autohide). |
| `nixdesktop.nwgDock.hotspotDelay` | null or int | `null` | Render `-hd` in milliseconds. |
| `nixdesktop.nwgDock.position` | enum `bottom`, `top`, `left` | `"bottom"` | Render `-p`. |
| `nixdesktop.nwgDock.iconSize` | positive int | `48` | Render `-i`. |
| `nixdesktop.nwgDock.output` | null or str | `null` | Render `-o` to pin the dock to one output. |
| `nixdesktop.nwgDock.launcher` | bool | `true` | Show the launcher button. |
| `nixdesktop.nwgDock.launcherPosition` | enum `start`, `end` | `"end"` | Render `-lp`. |
| `nixdesktop.nwgDock.launcherCommand` | null or str | `null` | Render `-c`. |
| `nixdesktop.nwgDock.workspaceSwitcher` | bool | `true` | Show the workspace switcher. |
| `nixdesktop.nwgDock.layer` | null or enum `overlay`, `top`, `bottom` | `null` | Render `-l`. |
| `nixdesktop.nwgDock.extraArgs` | list of str | `[]` | Further nwg-dock flags, appended verbatim. |
| `nixdesktop.nwgDock.command` | str | computed (read-only) | The rendered invocation. |

### eww — `nixdesktop.eww`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.eww.enable` | bool | `false` | Write eww configuration. |
| `nixdesktop.eww.yuck` | lines | `""` | Raw `eww.yuck` content. |
| `nixdesktop.eww.scss` | lines | `""` | Raw `eww.scss` content. |
| `nixdesktop.eww.scripts` | attrs of lines | `{}` | Executable helper scripts. |

### foot — `nixdesktop.foot`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.foot.enable` | bool | `false` | Write foot configuration. |
| `nixdesktop.foot.font` | str | — | Font family, without a size component. |
| `nixdesktop.foot.fontSize` | positive number | `8` | Font size in points. |
| `nixdesktop.foot.dpiAware` | bool | `false` | Render `dpi-aware`. |
| `nixdesktop.foot.padding.horizontal` | unsigned int | `2` | Horizontal padding in pixels. |
| `nixdesktop.foot.padding.vertical` | unsigned int | `2` | Vertical padding in pixels. |
| `nixdesktop.foot.scrollbackLines` | unsigned int | `1000` | Scrollback history length. |
| `nixdesktop.foot.colors.dark` | palette submodule | Breeze Dark | Palette rendered into `[colors-dark]`. |
| `nixdesktop.foot.colors.light` | null or palette submodule | `null` | Palette rendered into `[colors-light]`. |
| `nixdesktop.foot.colors.initialTheme` | enum `dark`, `light` | `"dark"` | `initial-color-theme`. |
| `nixdesktop.foot.colors.<dark\|light>.background` | str matching six hex digits | — | Background colour. |
| `nixdesktop.foot.colors.<dark\|light>.foreground` | str matching six hex digits | — | Foreground colour. |
| `nixdesktop.foot.colors.<dark\|light>.regular` | list of exactly 8 colours | — | ANSI colours 0–7. |
| `nixdesktop.foot.colors.<dark\|light>.bright` | list of exactly 8 colours | — | Bright ANSI colours 0–7. |
| `nixdesktop.foot.settings` | attrs of attrs of (str, int, float or bool) | `{}` | Additional foot.ini sections and keys. |

### thunar — `nixdesktop.thunar`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.thunar.enable` | bool | `false` | Write Thunar custom actions. |
| `nixdesktop.thunar.customActions` | attrs of submodule | one `Open Terminal Here` action | The whole `uca.xml` action set. |
| `nixdesktop.thunar.customActions.<name>.name` | str | — | Context-menu label. |
| `nixdesktop.thunar.customActions.<name>.command` | str | — | Command to run (no shell unless wrapped). |
| `nixdesktop.thunar.customActions.<name>.id` | str | `"nixdesktop-<name>"` | The action's `<unique-id>`. |
| `nixdesktop.thunar.customActions.<name>.description` | str | `""` | Tooltip text. |
| `nixdesktop.thunar.customActions.<name>.icon` | str | `""` | Icon name or path. |
| `nixdesktop.thunar.customActions.<name>.patterns` | list of str | `[ "*" ]` | Filename glob patterns. |
| `nixdesktop.thunar.customActions.<name>.fileTypes` | list of `directories`, `audio-files`, `image-files`, `other-files`, `text-files`, `video-files` | all six | Selection types the action appears for. |
| `nixdesktop.thunar.customActions.<name>.startupNotify` | bool | `false` | Emit `<startup-notify/>`. |
| `nixdesktop.thunar.customActions.<name>.range` | null or str | `null` | Selection-count restriction. |
| `nixdesktop.thunar.customActions.<name>.submenu` | null or str | `null` | Submenu name. |

### noctalia — `nixdesktop.noctalia`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.noctalia.enable` | bool | `false` | Enable the noctalia supplement and its upstream module settings. |
| `nixdesktop.noctalia.networkWidget` | bool | `true` | Include the network widget in the default bar layout. |
| `nixdesktop.noctalia.settings` | attrs | `{}` | Extra noctalia settings merged over the default bar layout. |

### startup — `nixdesktop.startup`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.startup` | list of str | `[]` | Raw shell commands a compositor module should run at session start. |

### cbar — `programs.cbar`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `programs.cbar.enable` | bool | `false` | Write the cbar panel's configuration, style, launcher, scripts and assets, and optionally its user service. |
| `programs.cbar.package` | null or package | — | The package providing `cbard`/`cbar`; `null` for a panel the system provides itself. Required when `systemd` is enabled. |
| `programs.cbar.systemd` | bool | `false` | Install a systemd user service that starts the daemon and reloads it on configuration change. |
| `programs.cbar.style` | lines or path | `""` | The stylesheet to apply to cbar; empty writes no file. |
| `programs.cbar.config` | null or JSON value | `null` | The panel configuration, serialised to `config.json`; null writes no file. |
| `programs.cbar.launcher` | null or JSON value | `null` | The integrated launcher's configuration, serialised to `launcher.json`; null writes no file. |
| `programs.cbar.scripts` | attrs of lines | `{}` | Executable helper scripts written below the cbar config directory's `scripts/` subdirectory. |
| `programs.cbar.assets` | attrs of lines | `{}` | Non-executable companion files written below the cbar config directory. |
| `programs.cbar.configDir` | str | computed (read-only) | The cbar configuration directory. |
| `programs.cbar.scriptsDir` | str | computed (read-only) | The cbar helper-script directory. |

### firefox user.js — `nixdesktop.firefox.userJs`

Declared by `home/firefox-user-js.nix`; exported as `homeManagerModules.firefoxUserJs`. For hosts
whose Firefox comes from the system package manager rather than Home Manager's `programs.firefox`:
an activation step discovers the default profile from `profiles.ini` in each candidate directory
and maintains one marker-delimited block of `user_pref(name, value);` lines in that profile's
`user.js`, leaving every line outside the markers untouched. The step runs before `reloadSystemd`,
so it needs no session bus.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixdesktop.firefox.userJs.enable` | bool | `false` | Maintain the managed `user.js` block in the default Firefox profile. |
| `nixdesktop.firefox.userJs.marker` | str | `"nixdesktop-firefox-user-js"` | Identifier used in the begin/end comment markers delimiting the managed block. |
| `nixdesktop.firefox.userJs.preferences` | attrs of bool, int or str | `{}` | Preferences written as `user_pref(name, value);` inside the managed block. Must be non-empty while enabled. |
| `nixdesktop.firefox.userJs.profileDirs` | list of str | `[".config/mozilla/firefox", ".mozilla/firefox"]` | Candidate Firefox profile directories relative to `$HOME` checked for `profiles.ini`. |
| `nixdesktop.firefox.userJs.legacyBlocks` | list of submodule (`begin`, `end`) | `[]` | Earlier marker pairs stripped from `user.js` before the current block is written, for zero-residue migrations. |
| `nixdesktop.firefox.userJs.renderedBlock` | str | computed (read-only) | The exact marker-delimited block rendered from `marker` and `preferences`. |
| `nixdesktop.firefox.userJs.renderedScript` | str | computed (read-only) | The exact activation shell script text. |

## Minimal usage

The flake input is referred to as `inputs.nixdesktop`. On a NixOS host, import the policy and the
NixOS backend together; the backend reads the option the policy declares.

```nix
{
  imports = [
    inputs.nixdesktop.nixosModules.desktop
    inputs.nixdesktop.nixosModules.backend
  ];

  nixdesktop.desktop = {
    enable = true;
    compositor = "niri";
    fileManager = "thunar";
    polkitAgent = "soteria";
  };

  nixdesktop.nixosBackend.enable = true;
}
```

A session instance and its launcher are separate opt-in modules. The compositor integration
supplies the `nixdesktop.launcher.compositors.<name>` descriptor.

```nix
{
  imports = [
    inputs.nixdesktop.nixosModules.session
    inputs.nixdesktop.nixosModules.launcher
  ];

  nixdesktop.sessions.primary = {
    compositor = "scroll";
    user = "user";
    delivery = "seated";
    environment = "primary";
    vt = 1;
    renderer = "software";
  };
}
```

A home-manager consumer imports only the components it wants, for example:

```nix
{
  imports = [
    inputs.nixdesktop.homeManagerModules.session
    inputs.nixdesktop.homeManagerModules.waybar
    inputs.nixdesktop.homeManagerModules.foot
  ];

  nixdesktop.session.enable = true;
  nixdesktop.session.bar.enable = true;

  nixdesktop.waybar.settings = {
    layer = "top";
    modules-right = [ "tray" "clock" ];
  };

  nixdesktop.foot.font = "monospace";
}
```

Neither the policy layer nor the shared-component layer installs software. A platform backend
reads `nixdesktop.want` and materializes the roles: this repo ships the NixOS backend, and nixarch
ships the Arch/CachyOS backend. The selected compositor is deliberately not one of those roles;
its integration product owns its runtime.

## Startup contract

Nothing in this repo spawns anything at session start on its own, because that would require
knowing a compositor's own startup syntax. `nixdesktop.startup` (`home/startup.nix`, also exported
standalone as `homeManagerModules.startup`) is a list of raw POSIX shell-command strings. Modules
that need something running at session start append to it; `homeManagerModules.noctalia` is one
example. A compositor module is expected to read `config.nixdesktop.startup` and wrap each entry
in its own native startup syntax.

## noctalia

`homeManagerModules.noctalia` is a supplement to noctalia's own upstream home-manager module, not a
replacement. It supplies the EGL-vendor-ICD fix that a nix-built GPU client needs on a non-NixOS
host, plus startup wiring through the startup contract. noctalia is not a flake input here; add it
as your own input and import both modules together:

```nix
imports = [
  inputs.noctalia.homeModules.default
  inputs.nixdesktop.homeManagerModules.noctalia
];
```

## Relation to sibling repositories

The flake takes these non-nixpkgs inputs:

| Input | Source | Used for |
|---|---|---|
| `home-manager` | upstream | Check-only: evaluating the serialized systemd user units produced by the session module. |
| `nixhost` | family repo | `lib.probeFact` / `lib.collectProbes` only; the session and launcher modules read `nixhost` facts defensively through them. |
| `system-manager` | upstream | Check-only: `lib.makeSystemConfig`, so checks can build a real system-manager configuration. |

No sibling `nix*` repository lists this repo as a flake input. Compositor integrations such as
nixciri and nixscroll are composed alongside nixdesktop by a host configuration (a hub), not
imported through this flake. The `nixdisplay.{monitors,layouts}` namespace is owned by the sibling
repo nixdisplay; `modules/session.nix` reads `nixdisplay.layouts` through `lib.probeFact` when
nixdisplay is composed, and evaluates normally when it is not.

The NixOS backend lives in this repo because resolving roles to nixpkgs attributes needs no
platform-specific package knowledge beyond nixpkgs itself. The Arch/CachyOS backend lives in
nixarch, because resolving a role to a pacman package name requires knowing Arch's repositories.

## Defaults

The policy defaults are the CPU-rendered option in each category, because GPU scene-graph toolkits
cost VRAM for work a CPU-side toolkit does for free. Two consequences are visible in the table
above: `fileManager` defaults to Thunar rather than Nautilus, and `polkitAgent` defaults to Soteria
rather than polkit-kde-agent. Full method and numbers are in
[`studies/rendering-cost.md`](studies/rendering-cost.md).

## Checks

`checks.<system>.<name>` are evaluation and rendering checks. `nix flake check` verifies that the
module outputs are modules but does not evaluate them on its own; these checks do.

| Check | Verifies |
|---|---|
| `idle-assembly` | The swayidle invocation assembled by `home/session.nix`. |
| `keyring` | The keyring provider assembly, the exactly-one-provider assertion, and the credential wiring. |
| `oo7-provisioning` | The system-level oo7 modules: credential provisioning and keyring-file bootstrap. |
| `oo7-memlock` | The system-manager oo7 memlock module against a real `makeSystemConfig`. |
| `browser-policies` | A real system-manager configuration and a real NixOS system: the rendered Chromium/Firefox managed policy JSON, the un-defaulted vault URL, and the named assertions. |
| `patchbay` | The patchbay unit shape and the StatusNotifierItem-host warning. |
| `session-restart-backoff` | That `RestartSec=` and the start-limit pair land in the rendered unit's correct sections. |
| `desk` | That `home/desk.nix` turns consumer host data into the tools' JSON configuration and one unit each, plus the kiosk units. |
| `cbar` | That `home/cbar.nix` writes the panel's files (scripts executable, assets not) and its optional systemd user service, through a real home-manager configuration. |
| `session-ordering-cycles` | The ordering-cycle guard in `home/session.nix`. |
| `compositor-follow` | `home/compositor-follow.nix`: ordered/unordered binding to a compositor target, standalone import, and each named assertion, through real home-manager configurations. |
| `firefox-user-js` | `home/firefox-user-js.nix`: the rendered block and script, the activation step's place in the DAG (after `writeBoundary`, before `reloadSystemd`), and each named assertion, through real home-manager configurations. |
| `foot-config` | The rendered `foot.ini`: palette flattening, boolean spelling, section names, and the restated-key assertions. |
| `thunar-actions` | The rendered `uca.xml`, including a `<unique-id>` on every action. |
| `gtk4-shell` | The ironbar and swaync file generators and the `unsetEnvironment` plumbing they use. |
| `file-manager` | A real NixOS system: that the file-manager role sets `programs.thunar`, `services.gvfs` and `services.tumbler`, not merely a package list. |
| `desk-ddc` | A real NixOS system: that `nixdesktop.desk.ddcAccess` enables `hardware.i2c`, renders udev rules for exactly the declared display DDC adapters (never SMBus/SMU), and defines the rules-trigger oneshot. |
| `input-substrate` | A real NixOS system: that the `input` role enables `services.keyd`. |
| `asset-roles` | A real NixOS system: that the five package-only roles reach `environment.systemPackages` and unfilled roles do not. |
| `session-devices` | The device sets derived from `nixhost` and the session assertions, including renamed-leaf decoys. |
| `launcher` | A real NixOS system and a real system-manager configuration: seated versus headless unit shapes, VT handling, and `WLR_DRM_DEVICES` from colon-free paths. |
| `theming-environment` | A real system-manager configuration: the `environment.etc.environment` write. |
| `desktops` | The desktop registry (`modules/desktops.nix`) through a real NixOS system, a real system-manager configuration and a real home-manager configuration: an identical registry on all three planes, the empty default, the duplicate-accent assertion, and rejection of accents that are not `#RRGGBB`. |

`checks/support.nix` is a shared helper, not a check output.

The repository's CI selects checks through `.ci/ccid.toml` and runs them with the pinned ccid
runner via `.ci/run-cached.sh`. The `verify` job selects `native`, `list` and `lock-start`; the
`heavy` job selects `all-systems` and is dispatch-only. The generated Forgejo workflows are
`.forgejo/workflows/ci.yml` and `.forgejo/workflows/heavy.yml`. `nix flake check` evaluates the
`checks` outputs directly.

## Licence

Outbound licence is `MIT OR Apache-2.0`. See `LICENSE-MIT` and `LICENSE-APACHE`; every source file carries `SPDX-License-Identifier: MIT OR Apache-2.0`.
