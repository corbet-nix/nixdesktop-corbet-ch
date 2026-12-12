# SPDX-License-Identifier: MIT OR Apache-2.0
# The cbar panel: the released glibc executables of the cbar repository (`cbard`, the panel, and `cbar`, its command line
# client), fetched by version and checksum; nothing is compiled here. They are dynamic (the panel is GTK4) and name no
# loader or library path, so autoPatchelf fits this store's loader and libraries to them, and the GTK wrapper sets the
# environment a GTK program needs (schemas, icon and pixbuf loaders, the Lua paths of the bar's Lua API).
#
# TO MOVE TO A NEW RELEASE: change `version` and the two `hash` values together. A hash is the release's SHA256SUMS line for the
# asset, as SRI: `nix hash convert --hash-algo sha256 --to sri <hex>`.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  wrapGAppsHook4,
  gobject-introspection,
  installShellFiles,
  patchelf,
  python3,
  gtk4,
  gtk4-layer-shell,
  gdk-pixbuf,
  glib,
  glib-networking,
  shared-mime-info,
  gsettings-desktop-schemas,
  adwaita-icon-theme,
  hicolor-icon-theme,
  librsvg,
  webp-pixbuf-loader,
  cairo,
  pango,
  graphene,
  libxkbcommon,
  libpulseaudio,
  libinput,
  libevdev,
  dbus,
  luajit,
  luajitPackages,
}:
let
  version = "0.20.0";
  asset =
    name: hash:
    fetchurl {
      url = "https://git.corbet.ch/corbet-fsl/cbar/releases/download/v${version}/${name}-v${version}-x86_64-unknown-linux-gnu";
      inherit hash;
    };
  lgi = luajitPackages.lgi;
in
stdenv.mkDerivation {
  pname = "cbar";
  inherit version;

  dontUnpack = true;
  dontBuild = true;
  # the executables are already stripped
  dontStrip = true;
  # autoPatchelf runs by hand in the install phase, before the GTK wrapper moves each executable to `.<name>-wrapped`, where the automatic pass would not look
  dontAutoPatchelf = true;

  nativeBuildInputs = [
    autoPatchelfHook
    wrapGAppsHook4
    gobject-introspection
    installShellFiles
    patchelf
    python3
  ];

  # Every library the executables name (autoPatchelf), and what GTK finds at run time (the wrapper).
  buildInputs = [
    stdenv.cc.cc.lib
    gtk4
    gtk4-layer-shell
    gdk-pixbuf
    glib
    glib-networking
    shared-mime-info
    gsettings-desktop-schemas
    adwaita-icon-theme
    hicolor-icon-theme
    cairo
    pango
    graphene
    libxkbcommon
    libpulseaudio
    libinput
    libevdev
    dbus
    luajit
  ];
  propagatedBuildInputs = [ gtk4 ];

  installPhase = ''
    runHook preInstall
    install -Dm755 ${asset "cbard" "sha256-GFixpkel5c7VbUMkDg/w+wO+DHbG/wTjWFfZal7CR1Y="} $out/bin/cbard
    install -Dm755 ${asset "cbar" "sha256-3ZkSffhycWUix6jbh3zENbBCh8vedTTsGar6KsOQFyM="} $out/bin/cbar
    # The executables name the store of the shell they were linked in (loader and library path). autoPatchelf replaces both, and the
    # old strings stay in the file as dead bytes, which would keep that whole store in this package's closure: they are blanked, and
    # every store path left in a file must be one the file now uses.
    declare -A oldRunpath oldInterpreter
    for f in cbard cbar; do
      oldRunpath[$f]=$(patchelf --print-rpath $out/bin/$f)
      oldInterpreter[$f]=$(patchelf --print-interpreter $out/bin/$f)
    done
    autoPatchelf $out/bin
    for f in cbard cbar; do
      python3 -I ${./blank-dead-paths.py} $out/bin/$f "''${oldRunpath[$f]}" "''${oldInterpreter[$f]}" "$(patchelf --print-rpath $out/bin/$f)" "$(patchelf --print-interpreter $out/bin/$f)"
    done
    runHook postInstall
  '';

  preFixup = ''
    gappsWrapperArgs+=(
      # thumbnailers
      --prefix XDG_DATA_DIRS : "${gdk-pixbuf}/share"
      --prefix XDG_DATA_DIRS : "${librsvg}/share"
      --prefix XDG_DATA_DIRS : "${webp-pixbuf-loader}/share"
      --prefix XDG_DATA_DIRS : "${shared-mime-info}/share"
      # gtk-launch
      --suffix PATH : "${lib.makeBinPath [ gtk4 ]}"
      # the bar's Lua API
      --prefix LUA_PATH : "./?.lua;${lgi}/share/lua/5.1/?.lua;${lgi}/share/lua/5.1/?/init.lua;${luajit}/share/lua/5.1/\?.lua;${luajit}/share/lua/5.1/?/init.lua"
      --prefix LUA_CPATH : "./?.so;${lgi}/lib/lua/5.1/?.so;${luajit}/lib/lua/5.1/?.so;${luajit}/lib/lua/5.1/loadall.so"
    )
  '';

  # The shell completions come from the client itself, so they are made once it is wrapped.
  postFixup = ''
    mkdir -p completions
    $out/bin/cbar --print-completions bash > completions/cbar.bash
    $out/bin/cbar --print-completions zsh > completions/_cbar
    $out/bin/cbar --print-completions fish > completions/cbar.fish
    installShellCompletion --cmd cbar \
      --bash completions/cbar.bash --fish completions/cbar.fish --zsh completions/_cbar
  '';

  # The client names the release, and the panel gets as far as its argument parser, which proves that every library it needs is found.
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    [ "$($out/bin/cbar --version)" = "cbar ${version}" ]
    $out/bin/cbard --help | grep -q -i usage
    runHook postInstallCheck
  '';

  meta = {
    description = "Opinionated GTK4 desktop panel with an integrated launcher";
    homepage = "https://git.corbet.ch/corbet-fsl/cbar";
    # FSL-1.1-ALv2 has no identifier in nixpkgs' license set. It is source-available and becomes Apache-2.0 two years after each release.
    license = {
      fullName = "Functional Source License, Version 1.1, ALv2 Future License";
      url = "https://fsl.software/FSL-1.1-ALv2.template.md";
      free = false;
      redistributable = true;
    };
    mainProgram = "cbar";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
