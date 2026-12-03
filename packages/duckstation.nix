# pacote personalizado do DuckStation via AppImage

{ pkgs }:

let
  pname = "duckstation";
  version = "0-unstable-2026-11-26";

  src = pkgs.fetchurl {
    url = "https://github.com/stenzek/duckstation/releases/download/latest/DuckStation-x64.AppImage";
    hash = "sha256-wTZu5ZM9gKnffsM3vwI9puuvklGLZd+KdsDcwXexeoI=";
  };

  appimageContents = pkgs.appimageTools.extractType2 {
    inherit pname version src;
  };

  appimage = pkgs.runCommand "${pname}-appimage-${version}" { } ''
    install -Dm755 ${src} $out/DuckStation.AppImage
  '';

  fhsLauncher = pkgs.writeShellScript "${pname}-fhs-launcher" ''
    exec "$APPDIR/AppRun" "$@"
  '';

  fhs = pkgs.buildFHSEnv (
    pkgs.appimageTools.defaultFhsEnvArgs
    // {
      inherit pname version;

      targetPkgs = pkgs: pkgs.appimageTools.defaultFhsEnvArgs.targetPkgs pkgs ++ [
        pkgs.vulkan-loader
      ];

      runScript = fhsLauncher;
    }
  );

  launcher = pkgs.writeShellScript "${pname}-launcher" ''
    set -euo pipefail

    appimage=${appimage}/DuckStation.AppImage
    launcher_path=$(${pkgs.coreutils}/bin/readlink -f "$0")
    mount_output=$(${pkgs.coreutils}/bin/mktemp)
    mount_pid=

    cleanup() {
      if [[ -n "$mount_pid" ]]; then
        kill "$mount_pid" 2>/dev/null || true
        wait "$mount_pid" 2>/dev/null || true
      fi
      ${pkgs.coreutils}/bin/rm -f "$mount_output"
    }
    trap cleanup EXIT

    FUSERMOUNT_PROG=/run/wrappers/bin/fusermount \
      "$appimage" --appimage-mount > "$mount_output" &
    mount_pid=$!

    mount_path=
    for attempt in {1..100}; do
      mount_path=$(${pkgs.coreutils}/bin/cat "$mount_output")
      if [[ -x "$mount_path/AppRun" ]]; then
        break
      fi
      if ! kill -0 "$mount_pid" 2>/dev/null; then
        if ! wait "$mount_pid"; then
          printf 'DuckStation AppImage FUSE mount failed.\\n' >&2
          exit 1
        fi
        break
      fi
      ${pkgs.coreutils}/bin/sleep 0.1
    done

    if [[ ! -x "$mount_path/AppRun" ]]; then
      printf 'DuckStation AppImage mount point was not created.\\n' >&2
      exit 1
    fi

    cd "$HOME"
    APPIMAGE="$launcher_path" APPDIR="$mount_path" ${fhs}/bin/duckstation "$@"
  '';
in
pkgs.stdenvNoCC.mkDerivation {
  inherit pname version;

  dontUnpack = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 ${launcher} "$out/bin/duckstation"
    install -Dm444 \
      ${appimageContents}/usr/share/applications/org.duckstation.DuckStation.desktop \
      "$out/share/applications/org.duckstation.DuckStation.desktop"
    substituteInPlace "$out/share/applications/org.duckstation.DuckStation.desktop" \
      --replace-fail 'TryExec=duckstation-qt' "TryExec=$out/bin/duckstation" \
      --replace-fail 'Exec=duckstation-qt %f' "Exec=$out/bin/duckstation %f"

    install -Dm444 \
      ${appimageContents}/usr/share/icons/hicolor/512x512/apps/org.duckstation.DuckStation.png \
      "$out/share/icons/hicolor/512x512/apps/org.duckstation.DuckStation.png"

    runHook postInstall
  '';

  meta = with pkgs.lib; {
    description = "emulador de ps1";
    homepage = "https://github.com/stenzek/duckstation";
    license = licenses.unfree;
    mainProgram = pname;
    platforms = [ "x86_64-linux" ];
  };
}
