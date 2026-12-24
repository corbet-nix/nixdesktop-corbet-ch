# SPDX-License-Identifier: MIT OR Apache-2.0
# The desk suite's per-machine tools (cddc, ckvm, cwhr): their released static binaries, fetched from the forge's package
# registry by version and checksum; nothing is compiled here. To move one tool to a new release, change its `version` and `hash`
# together: the hash is the release's SHA256SUMS line for the asset, as SRI (`nix hash convert --hash-algo sha256 --to sri <hex>`).
{
  lib,
  stdenvNoCC,
  fetchurl,
}:
let
  release =
    {
      name,
      version,
      hash,
      description,
    }:
    stdenvNoCC.mkDerivation {
      pname = name;
      inherit version;

      src = fetchurl {
        url = "https://git.corbet.ch/api/packages/corbet-nix/generic/${name}/${version}/${name}-v${version}-x86_64-unknown-linux-musl";
        inherit hash;
      };

      dontUnpack = true;
      dontBuild = true;
      # the binary stays byte-identical to the release (static: nothing to patch, already stripped)
      dontFixup = true;

      installPhase = ''
        runHook preInstall
        install -Dm755 $src $out/bin/${name}
        runHook postInstall
      '';

      meta = {
        inherit description;
        license = lib.licenses.lgpl3Only;
        mainProgram = name;
        platforms = [ "x86_64-linux" ];
        sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      };
    };
in
{
  cddc = release {
    name = "cddc";
    version = "0.1.1";
    hash = "sha256-8A02zo2a/95bVVkCuAeb9Z3T3TBYxc8cPx0O+K4tQW0=";
    description = "DDC/CI sensor: publishes which input each display shows (desk suite)";
  };
  ckvm = release {
    name = "ckvm";
    version = "0.1.7";
    hash = "sha256-Tat5MTrYRy9Uqx7jD7F4UZ9EvomdmrUT+ggTib+teO4=";
    description = "Device ownership per category, displays first (desk suite)";
  };
  cwhr = release {
    name = "cwhr";
    version = "0.1.1";
    hash = "sha256-StIu4GwiYefqLne+kOFGYbbzHgg1dNWuJRAekmsg1Rc=";
    description = "Where is the human: presence of one machine (desk suite)";
  };
}
