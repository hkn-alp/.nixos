{ ... }:

{
  nixpkgs.overlays = [
    (
      final: prev:
      let
        mkJavaUiWrap =
          {
            scale ? "1.0",
            nonReparenting ? true,
            binName ? null,
            extraArgs ? [ ],
          }:
          pkg:
          let
            targetBin = if binName != null then binName else (pkg.meta.mainProgram or pkg.pname);
            wrapperArgs =
              prev.lib.optionals nonReparenting [
                "--set-default"
                "_JAVA_AWT_WM_NONREPARENTING"
                "1"
              ]
              ++ [
                "--set-default"
                "JAVA_TOOL_OPTIONS"
                "-Dsun.java2d.uiScale=${scale}"
              ]
              ++ extraArgs;
          in
          prev.symlinkJoin {
            name = "${pkg.name}-java-ui-wrapped";
            paths = [ pkg ];
            nativeBuildInputs = [ prev.makeWrapper ];
            postBuild = ''
              if [ -e "$out/bin/${targetBin}" ]; then
                wrapProgram "$out/bin/${targetBin}" ${prev.lib.escapeShellArgs wrapperArgs}
              fi

              if [ -d "$out/share/applications" ]; then
                cp -rL --no-preserve=mode "$out/share/applications" "$out/share/applications.tmp"
                rm -rf "$out/share/applications"
                mv "$out/share/applications.tmp" "$out/share/applications"
                for f in "$out/share/applications"/*.desktop; do
                  [ -f "$f" ] || continue
                  substituteInPlace "$f" \
                    --replace-quiet "${pkg}/bin/" "$out/bin/"
                done
              fi
            '';
            meta = (pkg.meta or { }) // {
              mainProgram = targetBin;
            };
          };
      in
      {
        inherit mkJavaUiWrap;
        javaUiWrap = mkJavaUiWrap { };
      }
    )
  ];
}
