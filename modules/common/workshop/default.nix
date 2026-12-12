{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.exeteres.workshop;
  settings = pkgs.writeText "workshop-settings.json" (builtins.toJSON cfg.controller);
  plugin = pkgs.runCommand "opencode-workshop-plugin" {} ''
    mkdir -p "$out/runtime"
    substitute ${./plugin/index.ts} "$out/index.ts" \
      --replace-fail @config@ ${settings} \
      --replace-fail @adb@ ${lib.getExe' pkgs.android-tools "adb"} \
      --replace-fail @runner@ "$out/workshop-runner"
    substitute ${./plugin/runner.ts} "$out/runner.ts" \
      --replace-fail @config@ ${settings} \
      --replace-fail @adb@ ${lib.getExe' pkgs.android-tools "adb"}
    printf '#!%s\nexec %s "%s/runner.ts" "$@"\n' ${pkgs.runtimeShell} ${lib.getExe pkgs.bun} "$out" > "$out/workshop-runner"
    chmod +x "$out/workshop-runner"
    for module in ${./plugin/runtime}/*.ts; do
      case "$module" in
        *.test.ts) continue ;;
      esac
      cp "$module" "$out/runtime/"
    done
    cp ${./plugin/guidance.md} "$out/guidance.md"
    cat > "$out/package.json" <<'EOF'
    {"name":"opencode-workshop","type":"module","exports":{".":"./index.ts"}}
    EOF
  '';
in {
  options.exeteres.workshop = {
    enable = lib.mkEnableOption "the Workshop OpenCode V2 plugin";
    user = lib.mkOption {
      type = lib.types.str;
      description = "Local Workshop operator.";
    };
    controller = lib.mkOption {
      type = lib.types.submodule {
        options = lib.genAttrs ["functionId" "organizationId" "login"] (_: lib.mkOption {type = lib.types.str;});
      };
      description = "Workshop Function ID and OS Login identity metadata. Credentials come from the local YC profile.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [pkgs.yandex-cloud pkgs.git pkgs.openssh pkgs.rsync pkgs.scrcpy pkgs.util-linux pkgs.coreutils];
    environment.etc."opencode/workshop-plugin".source = plugin;
    environment.etc."opencode/opencode.json".text = builtins.toJSON {
      "$schema" = "https://opencode.ai/config.json";
      plugins = ["/etc/opencode/workshop-plugin"];
    };
  };
}
