{
  config,
  lib,
  pkgs,
  ...
}: let
  certificates =
    lib.imap1 (index: source: {
      inherit source;
      name = "extra-root-${toString index}.crt";
    })
    config.programs.firefox-flatpak.extraCertificates;
  policy = pkgs.writeText "firefox-flatpak-policies.json" (builtins.toJSON {
    policies.Certificates.Install = map (cert: "/app/etc/firefox/certificates/${cert.name}") certificates;
  });
  systemconfig = pkgs.runCommand "firefox-flatpak-systemconfig" {} ''
    install -Dm644 ${policy} "$out/policies/policies.json"
    ${lib.concatMapStringsSep "\n" (cert: ''
        install -Dm644 ${lib.escapeShellArg cert.source} "$out/certificates/${cert.name}"
      '')
      certificates}
  '';
in {
  options.programs.firefox-flatpak.extraCertificates = lib.mkOption {
    type = lib.types.listOf lib.types.path;
    default = [];
    description = "Additional root certificates trusted by Firefox Flatpak.";
  };

  config = lib.mkIf (lib.elem "org.mozilla.firefox" config.services.flatpak.packages) {
    home.activation.firefoxSystemconfig = lib.hm.dag.entryAfter ["linkGeneration"] ''
      target=${lib.escapeShellArg config.xdg.dataHome}/flatpak/extension/org.mozilla.firefox.systemconfig/${pkgs.stdenv.hostPlatform.parsed.cpu.name}/stable
      if [ -L "$target" ]; then
        case "$(${pkgs.coreutils}/bin/realpath "$target")" in
          /nix/store/*-firefox-flatpak-systemconfig|/nix/store/*-firefox-flatpak-yandex-systemconfig)
            run ${pkgs.coreutils}/bin/unlink "$target"
            ;;
          *) errorEcho "Refusing to replace unmanaged Firefox systemconfig link: $target"; exit 1 ;;
        esac
      fi

      # Flatpak needs real files inside the extension directory
      run ${pkgs.coreutils}/bin/install -Dm644 ${systemconfig}/policies/policies.json "$target/policies/policies.json"
      ${lib.concatMapStringsSep "\n" (cert: ''
          run ${pkgs.coreutils}/bin/install -Dm644 ${systemconfig}/certificates/${cert.name} "$target/certificates/${cert.name}"
        '')
        certificates}
    '';
  };
}
