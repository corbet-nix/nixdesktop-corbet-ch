# SPDX-License-Identifier: MIT OR Apache-2.0
# Evaluates home/desk.nix for real and asserts what a consumer's host data becomes: the two tools' JSON
# configuration (as data) and one session unit each. The configuration is what the daemons read at start;
# a key spelled wrong here is a daemon that refuses to start or, worse, a rule that silently never applies,
# so each name the tools' parsers use is pinned (cddc and ckvm `config.rs`).
{ pkgs, lib ? pkgs.lib }:
let
  support = import ./support.nix { inherit pkgs lib; };
  sessionStub = { lib, ... }: {
    options.nixdesktop.session.services = lib.mkOption { type = lib.types.attrsOf lib.types.anything; default = { }; };
  };
  homeStub = { lib, ... }: {
    options.home.packages = lib.mkOption { type = lib.types.listOf lib.types.package; default = [ ]; };
  };
  userStub = { lib, ... }: {
    options.systemd.user.services = lib.mkOption { type = lib.types.attrsOf lib.types.anything; default = { }; };
  };
  fake = name: pkgs.writeShellScriptBin name "true";
  eval = extra: (lib.evalModules {
    modules = [ support.hostStub sessionStub homeStub ../home/desk.nix { _module.args.pkgs = pkgs; } extra ];
  }).config;

  full = eval {
    nixdesktop.desk = {
      cddc = {
        enable = true;
        package = fake "cddc";
        ddcutil = "/usr/bin/ddcutil";
        udevadm = "/usr/bin/udevadm";
        displays = [{ id = "dell-u4323qe"; ddcModel = "DELL U4323QE"; ddcSerial = "DPMH1P3"; usbTriggers = [ "17e9:6000" ]; }];
      };
      ckvm = {
        enable = true;
        package = fake "ckvm";
        scrollmsg = "/run/system-manager/sw/bin/scrollmsg";
        udevadm = "/usr/bin/udevadm";
        displays = [{
          id = "dell-u4323qe";
          output = "Dell Inc. DELL U4323QE DPMH1P3";
          foreignInputs = [ "0x11" "0x12" ];
          dockUsb = [ "17e9:6000" ];
        }];
      };
    };
  };
  c = full.nixdesktop.desk;
  svc = full.nixdesktop.session.services;

  noActuator = eval {
    nixdesktop.desk.ckvm = {
      enable = true;
      package = fake "ckvm";
      displays = [{ id = "dell"; foreignInputs = [ "0x1b" ]; }];
    };
  };
  dry = eval {
    nixdesktop.desk.ckvm = {
      enable = true;
      package = fake "ckvm";
      dryRun = true;
      displays = [{ id = "dell"; foreignInputs = [ "0x1b" ]; }];
    };
  };
  withSocket = eval {
    nixdesktop.desk.ckvm = {
      enable = true;
      package = fake "ckvm";
      deskSocket = "/solid/homes/arch/richc/.local/state/ckvm/desk.sock";
      displays = [{ id = "dell"; foreignInputs = [ "0x1b" ]; }];
    };
  };
  empty = eval { nixdesktop.desk.cddc = { enable = true; package = fake "cddc"; }; };
  off = eval { };

  # desk-user.nix: a host with NO compositor session (the server). The session module's option is not declared at
  # all here, so this also proves the plain-user sink needs nothing of it.
  evalUser = extra: (lib.evalModules {
    modules = [ support.hostStub userStub homeStub ../home/desk-user.nix { _module.args.pkgs = pkgs; } extra ];
  }).config;
  user = evalUser {
    nixdesktop.desk = {
      cddc = {
        enable = true;
        package = fake "cddc";
        displays = [{ id = "dell-u4323qe"; ddcModel = "DELL U4323QE"; ddcSerial = "DPMH1P3"; }];
      };
      ckvm = {
        enable = true;
        package = fake "ckvm";
        displays = [{ id = "dell-u4323qe"; foreignInputs = [ "0x1b" ]; dockUsb = [ "17e9:6000" ]; }];
      };
    };
  };
  userCkvmOnly = evalUser {
    nixdesktop.desk.ckvm = { enable = true; package = fake "ckvm"; displays = [{ id = "dell"; foreignInputs = [ "0x1b" ]; }]; };
  };
  userOff = evalUser { };
  usvc = user.systemd.user.services;

  results = {
    "cddc's configuration carries the names its parser reads" =
      c.cddc.configData == {
        ddcutil = "/usr/bin/ddcutil";
        udevadm = "/usr/bin/udevadm";
        displays = [{ id = "dell-u4323qe"; ddc_model = "DELL U4323QE"; ddc_serial = "DPMH1P3"; usb_triggers = [ "17e9:6000" ]; }];
      };
    "ckvm's configuration carries the names its parser reads, the output by identity" =
      c.ckvm.configData == {
        scrollmsg = "/run/system-manager/sw/bin/scrollmsg";
        udevadm = "/usr/bin/udevadm";
        state_dir = "$XDG_RUNTIME_DIR/ckvm";
        displays = [{
          id = "dell-u4323qe";
          cddc_display = "dell-u4323qe";
          output = "Dell Inc. DELL U4323QE DPMH1P3";
          foreign_inputs = [ "0x11" "0x12" ];
          dock_usb = [ "17e9:6000" ];
        }];
      };
    "a display without an output is an actuator-none display: the key is absent, not null" =
      (builtins.head noActuator.nixdesktop.desk.ckvm.configData.displays) == { id = "dell"; cddc_display = "dell"; foreign_inputs = [ "0x1b" ]; dock_usb = [ ]; };
    "the desk socket is one absolute-path key, absent without it" =
      withSocket.nixdesktop.desk.ckvm.configData.desk_socket == "/solid/homes/arch/richc/.local/state/ckvm/desk.sock"
      && !(c.ckvm.configData ? desk_socket)
      && !(user.nixdesktop.desk.ckvm.configData ? desk_socket);
    "a relative desk socket path is refused" =
      !(builtins.tryEval (builtins.deepSeq (eval { nixdesktop.desk.ckvm.deskSocket = "desk.sock"; }).nixdesktop.desk.ckvm.deskSocket true)).success;
    "each tool becomes one session unit, started with its generated configuration" =
      lib.hasInfix "/bin/cddc --config " svc.cddc.command && lib.hasSuffix " daemon" svc.cddc.command
      && lib.hasInfix "/bin/ckvm --config " svc.ckvm.command && lib.hasSuffix " daemon" svc.ckvm.command;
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
      lib.hasInfix "/bin/cddc --config " usvc.cddc.Service.ExecStart && lib.hasSuffix " daemon" usvc.cddc.Service.ExecStart
      && lib.hasInfix "/bin/ckvm --config " usvc.ckvm.Service.ExecStart && lib.hasSuffix " daemon" usvc.ckvm.Service.ExecStart;
    "user sink: wanted by default.target (no compositor session), restarted on failure" =
      usvc.cddc.Install.WantedBy == [ "default.target" ] && usvc.ckvm.Install.WantedBy == [ "default.target" ]
      && usvc.cddc.Service.Restart == "on-failure" && usvc.ckvm.Service.Restart == "on-failure";
    "user sink: ckvm starts after cddc when both run here, and not otherwise" =
      usvc.ckvm.Unit.After == [ "cddc.service" ] && usvc.ckvm.Unit.Wants == [ "cddc.service" ]
      && !(usvc.cddc.Unit ? After)
      && !(userCkvmOnly.systemd.user.services.ckvm.Unit ? After);
    "user sink: the configuration data is the session sink's, an actuator-none display keeps its key absent" =
      user.nixdesktop.desk.ckvm.configData.displays == [{ id = "dell-u4323qe"; cddc_display = "dell-u4323qe"; foreign_inputs = [ "0x1b" ]; dock_usb = [ "17e9:6000" ]; }];
    "user sink: disabled by default, no unit appears" =
      userOff.systemd.user.services == { };
    "user sink: nothing is declared in the session module's option" =
      !(user.nixdesktop ? session);
    "session sink: defines no plain user service (the sink is the module chosen)" =
      !(full ? systemd);
  };
in
support.report "desk" results
