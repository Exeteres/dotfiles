{
  lib,
  pkgs,
}: let
  first = pkgs.writeText "first-root.crt" "first test root";
  second = pkgs.writeText "second-root.crt" "second test root";
  moduleFor = packages: certificates:
    import ../modules/home/programs/firefox.nix {
      inherit pkgs;
      lib = lib // {hm.dag.entryAfter = _: data: {inherit data;};};
      config = {
        programs.firefox-flatpak.extraCertificates = certificates;
        services.flatpak.packages = packages;
        xdg.dataHome = "${builtins.placeholder "out"}/data";
      };
    };
  activation = certificates:
    (moduleFor ["org.mozilla.firefox"] certificates).config.content.home.activation.firefoxSystemconfig.data;
in
  assert !(moduleFor [] []).config.condition;
    pkgs.runCommand "firefox-flatpak-certificate-tests" {
      nativeBuildInputs = [pkgs.jq];
    } ''
      run() { "$@"; }
      errorEcho() { echo "$*" >&2; }
      ${activation ["${first}" "${second}"]}
      policy="$target/policies/policies.json"
      jq -e '.policies.Certificates.Install | length == 2' "$policy"
      cmp ${first} "$target/certificates/extra-root-1.crt"
      cmp ${second} "$target/certificates/extra-root-2.crt"

      ${activation ["${second}"]}
      jq -e '.policies.Certificates.Install == ["/app/etc/firefox/certificates/extra-root-1.crt"]' "$policy"
      cmp ${second} "$target/certificates/extra-root-1.crt"

      ${activation []}
      jq -e '.policies.Certificates.Install == []' "$policy"
    ''
