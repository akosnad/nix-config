# TODO: minify the js file
{ stdenvNoCC, fetchFromGitHub }:
stdenvNoCC.mkDerivation rec {
  pname = "wallpanel";
  version = "4.69.1";

  src = fetchFromGitHub {
    owner = "j-a-n";
    repo = "lovelace-wallpanel";
    rev = "v${version}";
    hash = "sha256-pmoLVaQzP2zjassm7h6LfirKSZLfaAWVKYpvDbEjLL4=";
  };

  name = "${pname}-${version}";
  dontUnpack = true;
  installPhase = ''
    mkdir $out
    cp $src/${pname}.js "$out/${pname}.js"
  '';
}
