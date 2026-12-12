# SPDX-License-Identifier: MIT OR Apache-2.0
# nixdesktop.desk, the shared core: options, the tools' JSON configuration (as data), assertions, the CLIs on PATH, and
# the two units' command lines (`nixdesktop.desk.units`, internal). Where the units RUN is the sink module's business:
#   ./desk.nix       compositor-session components (nixdesktop.session.services), for the seats with a compositor;
#   ./desk-user.nix  plain user services wanted by default.target, for a host with no compositor session (the server).
# A consumer imports exactly one of the two (each imports this core).
#
# nixdesktop.desk -- the desk suite's per-machine components.
#
#   cddc  DDC/CI sensor: publishes which input each display shows (ch.corbet.Cddc1 on the session bus).
#   ckvm  device ownership: takes this machine's compositor output for a shared monitor away while the
#         monitor shows another machine, and gives it back (ch.corbet.Ckvm1).
#   cwhr  where the human is (here / remote / away) from ckvm's verdicts and Sunshine's streams; its one action is
#         `clck kiosk on|off`. Sunshine's `global_prep_cmd` calls `cwhr stream on|off` (the consumer wires that).
#   kioskd    clck's lock-less kiosk daemon (`clck kioskd`): shows the kiosk outputs on command, holds no lock.
#   kioskFeed a second cksk instance that streams the status boards to kioskd's live socket (the locker's own cksk
#             instance keeps feeding the locker).
#
# All are event-driven (no interval anywhere) and decide from THIS machine's sensors only: nothing here
# talks to another machine. The packages are the tools' released binaries (this flake's `packages.<system>.cddc`,
# `.ckvm`, `.cwhr`), the host data (display identities, input codes, the compositor output's identity) from the consuming
# infrastructure; this module only turns them into the tools' JSON configuration and a command line each.
# Nothing here names a desk, a host or a monitor.
{ config, lib, pkgs, ... }:
let
  cfg = config.nixdesktop.desk;
  json = pkgs.formats.json { };
  strip = lib.filterAttrs (_: v: v != null);

  cddcData = {
    inherit (cfg.cddc) ddcutil udevadm;
    displays = map
      (d: {
        inherit (d) id;
        ddc_model = d.ddcModel;
        ddc_serial = d.ddcSerial;
        usb_triggers = d.usbTriggers;
      })
      cfg.cddc.displays;
  };

  ckvmData = {
    inherit (cfg.ckvm) scrollmsg udevadm;
    state_dir = cfg.ckvm.stateDir;
    displays = map
      (d: strip {
        inherit (d) id;
        cddc_display = d.cddcDisplay;
        output = d.output;
        foreign_inputs = d.foreignInputs;
        dock_usb = d.dockUsb;
      })
      cfg.ckvm.displays;
  } // lib.optionalAttrs (cfg.ckvm.deskSocket != null) { desk_socket = cfg.ckvm.deskSocket; }
    // lib.optionalAttrs (cfg.ckvm.locations != [ ]) {
      locations = map
        (l: {
          inherit (l) id need;
          evidence = map
            (e: strip {
              inherit (e) name display ssid;
              usb = if e.usb == [ ] then null else e.usb;
              gateway_mac = e.gatewayMac;
            })
            l.evidence;
        })
        cfg.ckvm.locations;
    };
in
{
  options.nixdesktop.desk = {
    cddc = {
      enable = lib.mkEnableOption "cddc, the DDC/CI sensor for displays";
      package = lib.mkOption { type = lib.types.package; description = "The cddc package (the cddc repository's own flake)."; };
      ddcutil = lib.mkOption { type = lib.types.str; default = "ddcutil"; description = "The ddcutil binary (an absolute path on hosts that install it outside Nix)."; };
      udevadm = lib.mkOption { type = lib.types.str; default = "udevadm"; description = "The udevadm binary."; };
      displays = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule {
          options = {
            id = lib.mkOption { type = lib.types.str; description = "Name on the bus and in the journal."; };
            ddcModel = lib.mkOption { type = lib.types.str; description = "ddcutil's --model: the display is selected by identity, never by i2c bus number."; };
            ddcSerial = lib.mkOption { type = lib.types.str; description = "ddcutil's --sn."; };
            usbTriggers = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "vvvv:pppp USB ids (the dock whose hub follows the monitor's KVM) whose add/remove triggers a read.";
            };
          };
        });
        default = [ ];
        description = "The displays to watch.";
      };
      configData = lib.mkOption { type = lib.types.attrs; readOnly = true; internal = true; default = cddcData; description = "The configuration as data (for checks)."; };
    };

    ckvm = {
      enable = lib.mkEnableOption "ckvm, device ownership per category (displays first)";
      package = lib.mkOption { type = lib.types.package; description = "The ckvm package (the ckvm repository's own flake)."; };
      scrollmsg = lib.mkOption { type = lib.types.str; default = "scrollmsg"; description = "The compositor's IPC client."; };
      udevadm = lib.mkOption { type = lib.types.str; default = "udevadm"; description = "The udevadm binary."; };
      stateDir = lib.mkOption { type = lib.types.str; default = "$XDG_RUNTIME_DIR/ckvm"; description = "Where the 'output is held off by this daemon' markers live (a tmpfs)."; };
      dryRun = lib.mkOption { type = lib.types.bool; default = false; description = "Read everything, log what would change, change nothing."; };
      deskSocket = lib.mkOption {
        type = lib.types.nullOr (lib.types.strMatching "/.*");
        default = null;
        description = ''
          Serve the desk socket at this ABSOLUTE path: the one crossing of the suite, inside one physical machine (a
          container that cannot sense the monitor's KVM reads the verdicts of the machine it lives on, through a directory
          they share). null: no socket. The reader is `ckvm desk` or the library's `desk::follow`.
        '';
      };
      locations = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule {
          options = {
            id = lib.mkOption { type = lib.types.str; description = "The location's name (\"home-desk\")."; };
            need = lib.mkOption { type = lib.types.ints.positive; description = "How many pieces of evidence must match (a quorum)."; };
            evidence = lib.mkOption {
              type = lib.types.nonEmptyListOf (lib.types.submodule {
                options = {
                  name = lib.mkOption { type = lib.types.str; description = "Name of the piece of evidence."; };
                  usb = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ ]; description = "vvvv:pppp USB ids that must all be on this machine's buses."; };
                  display = lib.mkOption { type = lib.types.nullOr lib.types.str; default = null; description = "The identity (\"make model serial\") of a display that must be connected."; };
                  ssid = lib.mkOption { type = lib.types.nullOr lib.types.str; default = null; description = "The Wi-Fi network the machine must be associated with."; };
                  gatewayMac = lib.mkOption { type = lib.types.nullOr lib.types.str; default = null; description = "The default gateway's HARDWARE address (aa:bb:cc:dd:ee:ff). Never an IP address: the home IP changes daily."; };
                };
              });
              description = "The recognition recipe: each piece is a conjunction of the facts it declares.";
            };
          };
        });
        default = [ ];
        description = ''
          Where this machine can be and how each place is recognised (cdsk's data, ckvm 0.1.7): `ckvm locate` evaluates it.
          Empty: the key is absent from the configuration. Nothing here names a place; the consumer's data does.
        '';
      };
      displays = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule ({ config, ... }: {
          options = {
            id = lib.mkOption { type = lib.types.str; description = "Name on the bus and in the journal."; };
            cddcDisplay = lib.mkOption { type = lib.types.str; default = config.id; defaultText = lib.literalExpression "id"; description = "cddc's id for the same display."; };
            output = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = ''
                The compositor output by IDENTITY ("make model serial"), never by connector. null: this machine
                never acts on the display (the actuator is `none`): ckvm only publishes verdicts.
              '';
            };
            foreignInputs = lib.mkOption {
              type = lib.types.nonEmptyListOf lib.types.str;
              description = "Monitor inputs that mean 'another machine' (\"0x12\" and \"18\" are one code).";
            };
            dockUsb = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ ]; description = "vvvv:pppp USB ids of the dock whose hub follows the monitor's KVM."; };
          };
        }));
        default = [ ];
        description = "The displays to decide for.";
      };
      configData = lib.mkOption { type = lib.types.attrs; readOnly = true; internal = true; default = ckvmData; description = "The configuration as data (for checks)."; };
    };

    cwhr = {
      enable = lib.mkEnableOption "cwhr, where the human is (here / remote / away), driving the lock-less kiosk";
      package = lib.mkOption { type = lib.types.package; description = "The cwhr package (the cwhr repository's own flake)."; };
      deskSocket = lib.mkOption {
        type = lib.types.nullOr (lib.types.strMatching "/.*");
        default = null;
        description = "ckvm's desk socket to read (absolute). null: cwhr's own default, `$XDG_STATE_HOME/ckvm/desk.sock`.";
      };
      clckControl = lib.mkOption {
        type = lib.types.nullOr (lib.types.strMatching "/.*");
        default = null;
        description = "clck kioskd's control socket (absolute). null: cwhr's own default, `$XDG_RUNTIME_DIR/clck-control.sock`.";
      };
      device = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "The ckvm device id whose verdict means \"the KVM is here\". null: cwhr's own default.";
      };
    };

    kioskd = {
      enable = lib.mkEnableOption "clck kioskd, the kiosk on the kiosk outputs without a session lock";
      package = lib.mkOption {
        type = lib.types.package;
        description = "A package whose bin/clck is the clck to run (on the Arch seats the wrapper around the system binary: the locker's PAM stack is the host's, never a Nix one).";
      };
    };

    kioskFeed = {
      enable = lib.mkEnableOption "a cksk instance feeding kioskd's live socket";
      package = lib.mkOption {
        type = lib.types.package;
        description = "A package whose bin/cksk is the cksk to run (the same one the locker's feed uses).";
      };
      socket = lib.mkOption {
        type = lib.types.str;
        default = "%t/clck-live.sock";
        description = "kioskd's live frame socket (`%t` is the user's runtime directory; kioskd's default is `$XDG_RUNTIME_DIR/clck-live.sock`).";
      };
    };

    units = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule { options = {
        command = lib.mkOption { type = lib.types.str; };
        description = lib.mkOption { type = lib.types.str; };
        after = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ ]; };
        environment = lib.mkOption { type = lib.types.attrsOf lib.types.str; default = { }; };
        partOf = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Units whose stop or restart (a crash-restart included) is propagated to this one: a consumer that must be told again after the peer came back (cwhr after kioskd) restarts with it.";
        };
      }; });
      internal = true;
      default = { };
      description = "The enabled tools' units as data (command line, description, ordering): what a sink module turns into units.";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.cddc.enable {
      assertions = [{
        assertion = cfg.cddc.displays != [ ];
        message = "nixdesktop.desk.cddc.enable needs at least one display in nixdesktop.desk.cddc.displays";
      }];
      # The CLI (`cddc status`, `cddc read <id>`) is part of the tool: on PATH for the operator.
      home.packages = [ cfg.cddc.package ];
      nixdesktop.desk.units.cddc = {
        command = "${cfg.cddc.package}/bin/cddc --config ${json.generate "cddc.json" cddcData} daemon";
        description = "cddc: which input each display shows (DDC/CI, on events)";
      };
    })
    (lib.mkIf cfg.ckvm.enable {
      assertions = [{
        assertion = cfg.ckvm.displays != [ ];
        message = "nixdesktop.desk.ckvm.enable needs at least one display in nixdesktop.desk.ckvm.displays";
      }];
      # The CLI (`ckvm verdicts`, `ckvm explain <id>`, `ckvm pin <id> on|auto`: the human's override) on PATH.
      home.packages = [ cfg.ckvm.package ];
      # The daemon's configuration at the CLI's default place (the very store file the unit passes with --config), so
      # `ckvm locate` and the other commands that read the configuration work from a shell without an argument.
      xdg.configFile."ckvm/config.json".source = json.generate "ckvm.json" ckvmData;
      nixdesktop.desk.units.ckvm = {
        command = "${cfg.ckvm.package}/bin/ckvm --config ${json.generate "ckvm.json" ckvmData}${lib.optionalString cfg.ckvm.dryRun " --dry-run"} daemon";
        description = "ckvm: which machine has the display, and the output that follows (on events)";
        # ckvm asks cddc over the session bus: start it after cddc when cddc runs here too.
        after = lib.optional cfg.cddc.enable "cddc.service";
      };
    })
    (lib.mkIf cfg.kioskd.enable {
      nixdesktop.desk.units.kioskd = {
        command = "${cfg.kioskd.package}/bin/clck kioskd";
        description = "clck kioskd: the kiosk on the kiosk outputs without a lock (shown on command only)";
      };
    })
    (lib.mkIf cfg.kioskFeed.enable {
      assertions = [{
        assertion = cfg.kioskd.enable;
        message = "nixdesktop.desk.kioskFeed.enable streams to kioskd: it needs nixdesktop.desk.kioskd.enable";
      }];
      nixdesktop.desk.units.kiosk-feed = {
        command = "${cfg.kioskFeed.package}/bin/cksk";
        description = "cksk: status boards for kioskd's live socket";
        after = [ "kioskd.service" ];
        # A restarted kioskd has a new frame socket: the feed restarts with it instead of hoping to reconnect.
        partOf = [ "kioskd.service" ];
        environment.CLCK_SOCKET = cfg.kioskFeed.socket;
      };
    })
    (lib.mkIf cfg.cwhr.enable {
      # The CLI (`cwhr state`, `cwhr pin here|remote|away|auto`: the human's override) on PATH.
      home.packages = [ cfg.cwhr.package ];
      nixdesktop.desk.units.cwhr = {
        command = lib.concatStringsSep " " (
          [ "${cfg.cwhr.package}/bin/cwhr" "daemon" ]
          ++ lib.optionals (cfg.cwhr.deskSocket != null) [ "--desk-socket" (lib.escapeShellArg cfg.cwhr.deskSocket) ]
          ++ lib.optionals (cfg.cwhr.clckControl != null) [ "--clck-control" (lib.escapeShellArg cfg.cwhr.clckControl) ]
          ++ lib.optionals (cfg.cwhr.device != null) [ "--device" (lib.escapeShellArg cfg.cwhr.device) ]
        );
        description = "cwhr: where the human is, and the kiosk that follows (on events)";
        after = lib.optional cfg.kioskd.enable "kioskd.service";
        # cwhr sends the desired kiosk state at its START (and on changes): a kioskd that came back dark is told again
        # because cwhr restarts with it. No timer, no polling.
        partOf = lib.optional cfg.kioskd.enable "kioskd.service";
      };
    })
  ];
}
