# SPDX-License-Identifier: MIT OR Apache-2.0
# Evaluates home/desk.nix for real and asserts what a consumer's host data becomes: the two tools' JSON
# configuration (as data) and one session unit each, plus the lock-less kiosk's three units (kioskd, its cksk feed, cwhr). The configuration is what the daemons read at start;
# a key spelled wrong here is a daemon that refuses to start or, worse, a rule that silently never applies,
# so each name the tools' parsers use is pinned (cddc and ckvm `config.rs`).
{
  pkgs,
  lib ? pkgs.lib,
}:
let
  support = import ./support.nix { inherit pkgs lib; };
  sessionStub = { lib, ... }: {
    options.nixdesktop.session.services = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
    };
  };
  homeStub = { lib, ... }: {
    options.home.packages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
    };
    options.xdg.configFile = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
    };
  };
  userStub = { lib, ... }: {
    options.systemd.user.services = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
    };
  };
  fake = name: pkgs.writeShellScriptBin name "true";
  eval =
    extra:
    (lib.evalModules {
      modules = [
        support.hostStub
        sessionStub
        homeStub
        ../home/desk.nix
        { _module.args.pkgs = pkgs; }
        extra
      ];
    }).config;

  full = eval {
    nixdesktop.desk = {
      cddc = {
        enable = true;
        package = fake "cddc";
        ddcutil = "/usr/bin/ddcutil";
        udevadm = "/usr/bin/udevadm";
        displays = [
          {
            id = "acme-m4000";
            ddcModel = "ACME M4000";
            ddcSerial = "SN0000001";
            usbTriggers = [ "1234:5678" ];
          }
        ];
      };
      ckvm = {
        enable = true;
        package = fake "ckvm";
        scrollmsg = "/run/system-manager/sw/bin/scrollmsg";
        udevadm = "/usr/bin/udevadm";
        displays = [
          {
            id = "acme-m4000";
            output = "Acme Inc. ACME M4000 SN0000001";
            foreignInputs = [
              "0x11"
              "0x12"
            ];
            dockUsb = [ "1234:5678" ];
          }
        ];
      };
    };
  };
  c = full.nixdesktop.desk;
  svc = full.nixdesktop.session.services;

  noActuator = eval {
    nixdesktop.desk.ckvm = {
      enable = true;
      package = fake "ckvm";
      displays = [
        {
          id = "dell";
          foreignInputs = [ "0x1b" ];
        }
      ];
    };
  };
  dry = eval {
    nixdesktop.desk.ckvm = {
      enable = true;
      package = fake "ckvm";
      dryRun = true;
      displays = [
        {
          id = "dell";
          foreignInputs = [ "0x1b" ];
        }
      ];
    };
  };
  withSocket = eval {
    nixdesktop.desk.ckvm = {
      enable = true;
      package = fake "ckvm";
      deskSocket = "/srv/homes/user/.local/state/ckvm/desk.sock";
      displays = [
        {
          id = "dell";
          foreignInputs = [ "0x1b" ];
        }
      ];
    };
  };
  withLocations = eval {
    nixdesktop.desk.ckvm = {
      enable = true;
      package = fake "ckvm";
      displays = [
        {
          id = "dell";
          foreignInputs = [ "0x1b" ];
        }
      ];
      locations = [
        {
          id = "home-desk";
          need = 2;
          evidence = [
            {
              name = "dock";
              usb = [ "1234:5678" ];
            }
            {
              name = "screen";
              display = "Acme Inc. ACME M4000 SN0000001";
            }
            {
              name = "network";
              ssid = "EXAMPLE-WIFI";
              gatewayMac = "02:00:00:00:00:01";
            }
          ];
        }
      ];
    };
  };
  empty = eval {
    nixdesktop.desk.cddc = {
      enable = true;
      package = fake "cddc";
    };
  };
  off = eval { };

  # The kiosk without a lock (clck kioskd), its cksk feed and cwhr: command lines, not JSON.
  kioskFull = eval {
    nixdesktop.desk = {
      kioskd = {
        enable = true;
        package = fake "clck";
      };
      kioskFeed = {
        enable = true;
        package = fake "cksk";
      };
      cwhr = {
        enable = true;
        package = fake "cwhr";
        deskSocket = "/home/user/.local/state/ckvm/desk.sock";
        device = "acme-m4000";
      };
    };
  };
  ksvc = kioskFull.nixdesktop.session.services;
  cwhrBare = eval {
    nixdesktop.desk.cwhr = {
      enable = true;
      package = fake "cwhr";
    };
  };
  feedWithoutDaemon = eval {
    nixdesktop.desk.kioskFeed = {
      enable = true;
      package = fake "cksk";
    };
  };

  # desk-user.nix: a host with NO compositor session (the server). The session module's option is not declared at
  # all here, so this also proves the plain-user sink needs nothing of it.
  evalUser =
    extra:
    (lib.evalModules {
      modules = [
        support.hostStub
        userStub
        homeStub
        ../home/desk-user.nix
        { _module.args.pkgs = pkgs; }
        extra
      ];
    }).config;
  user = evalUser {
    nixdesktop.desk = {
      cddc = {
        enable = true;
        package = fake "cddc";
        displays = [
          {
            id = "acme-m4000";
            ddcModel = "ACME M4000";
            ddcSerial = "SN0000001";
          }
        ];
      };
      ckvm = {
        enable = true;
        package = fake "ckvm";
        displays = [
          {
            id = "acme-m4000";
            foreignInputs = [ "0x1b" ];
            dockUsb = [ "1234:5678" ];
          }
        ];
      };
    };
  };
  userCkvmOnly = evalUser {
    nixdesktop.desk.ckvm = {
      enable = true;
      package = fake "ckvm";
      displays = [
        {
          id = "dell";
          foreignInputs = [ "0x1b" ];
        }
      ];
    };
  };
  userOff = evalUser { };
  usvc = user.systemd.user.services;
  kioskUser = evalUser {
    nixdesktop.desk = {
      kioskd = {
        enable = true;
        package = fake "clck";
      };
      kioskFeed = {
        enable = true;
        package = fake "cksk";
      };
      cwhr = {
        enable = true;
        package = fake "cwhr";
      };
    };
  };
  kusvc = kioskUser.systemd.user.services;

  results = {
    "cddc's configuration carries the names its parser reads" =
      c.cddc.configData == {
        ddcutil = "/usr/bin/ddcutil";
        udevadm = "/usr/bin/udevadm";
        displays = [
          {
            id = "acme-m4000";
            ddc_model = "ACME M4000";
            ddc_serial = "SN0000001";
            usb_triggers = [ "1234:5678" ];
          }
        ];
      };
    "ckvm's configuration carries the names its parser reads, the output by identity" =
      c.ckvm.configData == {
        scrollmsg = "/run/system-manager/sw/bin/scrollmsg";
        udevadm = "/usr/bin/udevadm";
        state_dir = "$XDG_RUNTIME_DIR/ckvm";
        displays = [
          {
            id = "acme-m4000";
            cddc_display = "acme-m4000";
            output = "Acme Inc. ACME M4000 SN0000001";
            foreign_inputs = [
              "0x11"
              "0x12"
            ];
            dock_usb = [ "1234:5678" ];
          }
        ];
      };
    "a display without an output is an actuator-none display: the key is absent, not null" =
      (builtins.head noActuator.nixdesktop.desk.ckvm.configData.displays) == {
        id = "dell";
        cddc_display = "dell";
        foreign_inputs = [ "0x1b" ];
        dock_usb = [ ];
      };
    "the desk socket is one absolute-path key, absent without it" =
      withSocket.nixdesktop.desk.ckvm.configData.desk_socket
      == "/srv/homes/user/.local/state/ckvm/desk.sock"
      && !(c.ckvm.configData ? desk_socket)
      && !(user.nixdesktop.desk.ckvm.configData ? desk_socket);
    "a location recipe becomes the keys ckvm's parser reads, nulls and empty lists dropped" =
      withLocations.nixdesktop.desk.ckvm.configData.locations == [
        {
          id = "home-desk";
          need = 2;
          evidence = [
            {
              name = "dock";
              usb = [ "1234:5678" ];
            }
            {
              name = "screen";
              display = "Acme Inc. ACME M4000 SN0000001";
            }
            {
              name = "network";
              ssid = "EXAMPLE-WIFI";
              gateway_mac = "02:00:00:00:00:01";
            }
          ];
        }
      ];
    "ckvm's configuration is also at the CLI's default path: the very store file the unit passes to the daemon" =
      let
        plain = builtins.unsafeDiscardStringContext;
      in
      lib.hasInfix (plain (toString full.xdg.configFile."ckvm/config.json".source)) (
        plain svc.ckvm.command
      )
      && lib.hasInfix (plain (toString user.xdg.configFile."ckvm/config.json".source)) (
        plain usvc.ckvm.Service.ExecStart
      )
      && off.xdg.configFile == { };
    "without locations the key is absent, so every existing configuration renders byte for byte as before" =
      !(c.ckvm.configData ? locations) && !(noActuator.nixdesktop.desk.ckvm.configData ? locations);
    "a quorum of zero is refused at evaluation" =
      !(builtins.tryEval (
        builtins.deepSeq
          (eval {
            nixdesktop.desk.ckvm.locations = [
              {
                id = "x";
                need = 0;
                evidence = [
                  {
                    name = "n";
                    ssid = "s";
                  }
                ];
              }
            ];
          }).nixdesktop.desk.ckvm.locations
          true
      )).success;
    "a relative desk socket path is refused" =
      !(builtins.tryEval (
        builtins.deepSeq
          (eval { nixdesktop.desk.ckvm.deskSocket = "desk.sock"; }).nixdesktop.desk.ckvm.deskSocket
          true
      )).success;
    "each tool becomes one session unit, started with its generated configuration" =
      lib.hasInfix "/bin/cddc --config " svc.cddc.command
      && lib.hasSuffix " daemon" svc.cddc.command
      && lib.hasInfix "/bin/ckvm --config " svc.ckvm.command
      && lib.hasSuffix " daemon" svc.ckvm.command;
    "a dry run adds the flag before the subcommand" =
      lib.hasInfix " --dry-run daemon" dry.nixdesktop.session.services.ckvm.command;
    "no dry run by default" = !(lib.hasInfix "--dry-run" svc.ckvm.command);
    "an enabled tool without a display is an assertion, not a silent no-op" =
      lib.length (support.firedMessages empty) == 1
      && lib.hasInfix "at least one display" (lib.head (support.firedMessages empty));
    "disabled by default: no unit appears and nothing is installed" =
      off.nixdesktop.session.services == { } && off.home.packages == [ ];
    "an enabled tool puts its package (with the CLI the human overrides through) on PATH" =
      lib.length full.home.packages == 2;

    "user sink: one plain user service per tool, started with its generated configuration" =
      lib.hasInfix "/bin/cddc --config " usvc.cddc.Service.ExecStart
      && lib.hasSuffix " daemon" usvc.cddc.Service.ExecStart
      && lib.hasInfix "/bin/ckvm --config " usvc.ckvm.Service.ExecStart
      && lib.hasSuffix " daemon" usvc.ckvm.Service.ExecStart;
    "user sink: wanted by default.target (no compositor session), restarted on failure" =
      usvc.cddc.Install.WantedBy == [ "default.target" ]
      && usvc.ckvm.Install.WantedBy == [ "default.target" ]
      && usvc.cddc.Service.Restart == "on-failure"
      && usvc.ckvm.Service.Restart == "on-failure";
    "user sink: ckvm starts after cddc when both run here, and not otherwise" =
      usvc.ckvm.Unit.After == [ "cddc.service" ]
      && usvc.ckvm.Unit.Wants == [ "cddc.service" ]
      && !(usvc.cddc.Unit ? After)
      && !(userCkvmOnly.systemd.user.services.ckvm.Unit ? After);
    "user sink: the configuration data is the session sink's, an actuator-none display keeps its key absent" =
      user.nixdesktop.desk.ckvm.configData.displays == [
        {
          id = "acme-m4000";
          cddc_display = "acme-m4000";
          foreign_inputs = [ "0x1b" ];
          dock_usb = [ "1234:5678" ];
        }
      ];
    "user sink: disabled by default, no unit appears" = userOff.systemd.user.services == { };
    "user sink: nothing is declared in the session module's option" = !(user.nixdesktop ? session);
    "session sink: defines no plain user service (the sink is the module chosen)" = !(full ? systemd);

    "kiosk: kioskd runs the clck of the package given, as `clck kioskd`" =
      lib.hasSuffix "/bin/clck kioskd" ksvc.kioskd.command;
    "kiosk: the feed is cksk with CLCK_SOCKET on kioskd's live socket (never the locker's)" =
      lib.hasSuffix "/bin/cksk" ksvc.kiosk-feed.command
      && ksvc.kiosk-feed.environment == { CLCK_SOCKET = "%t/clck-live.sock"; };
    "kiosk: cwhr carries exactly the flags that were set, escaped" =
      lib.hasSuffix "/bin/cwhr daemon --desk-socket /home/user/.local/state/ckvm/desk.sock --device acme-m4000" ksvc.cwhr.command
      && lib.hasSuffix "/bin/cwhr daemon" cwhrBare.nixdesktop.session.services.cwhr.command;
    "kiosk: cwhr puts its CLI (state, pin) on PATH, the other two add nothing" =
      lib.length kioskFull.home.packages == 1;
    "kiosk: a feed without its kioskd is an assertion" =
      lib.length (support.firedMessages feedWithoutDaemon) == 1
      && lib.hasInfix "needs nixdesktop.desk.kioskd.enable" (
        lib.head (support.firedMessages feedWithoutDaemon)
      );
    "kiosk: the units the session sink already rendered gain no environment" =
      svc.cddc.environment == { } && svc.ckvm.environment == { };
    "kiosk: a relative socket path is refused" =
      !(builtins.tryEval (
        builtins.deepSeq
          (eval { nixdesktop.desk.cwhr.deskSocket = "desk.sock"; }).nixdesktop.desk.cwhr.deskSocket
          true
      )).success;
    "kiosk, user sink: the feed's environment becomes the unit's Environment, other units carry none" =
      kusvc.kiosk-feed.Service.Environment == [ "CLCK_SOCKET=%t/clck-live.sock" ]
      && !(usvc.cddc.Service ? Environment)
      && !(kusvc.kioskd.Service ? Environment);
    "kiosk, user sink: the feed and cwhr start after kioskd" =
      kusvc.kiosk-feed.Unit.After == [ "kioskd.service" ]
      && kusvc.cwhr.Unit.After == [ "kioskd.service" ];
    "kiosk: the feed and cwhr are part of kioskd (they restart with it), next to the graphical session" =
      ksvc.kiosk-feed.partOf == [
        "graphical-session.target"
        "kioskd.service"
      ]
      &&
        ksvc.cwhr.partOf == [
          "graphical-session.target"
          "kioskd.service"
        ]
      && !(ksvc ? kioskd && ksvc.kioskd ? partOf);
    "kiosk: cwhr without a kioskd here is part of nothing extra, and the existing units keep the session default" =
      !(cwhrBare.nixdesktop.session.services.cwhr ? partOf)
      && !(svc.cddc ? partOf)
      && !(svc.ckvm ? partOf);
    "kiosk, user sink: the feed and cwhr are PartOf=kioskd.service, kioskd itself is not" =
      kusvc.kiosk-feed.Unit.PartOf == [ "kioskd.service" ]
      && kusvc.cwhr.Unit.PartOf == [ "kioskd.service" ]
      && !(kusvc.kioskd.Unit ? PartOf)
      && !(usvc.ckvm.Unit ? PartOf);
  };
in
support.report "desk" results
