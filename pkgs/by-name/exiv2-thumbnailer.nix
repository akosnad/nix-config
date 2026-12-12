{ lib
, stdenvNoCC
, fetchFromGitHub
, nix-update-script
, imagemagick
, exiv2
, coreutils
, findutils
, gnused
, makeWrapper
, which
, exiftool
,
}:

stdenvNoCC.mkDerivation (_finalAttrs: {
  pname = "exiv2-thumbnailer";
  version = "0-unstable-2026-10-26";
  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "emuskardin";
    repo = "nautilus-raw-thumbnails";
    rev = "ddab56adeebe17130f427ad8db53e70cecaf423a";
    hash = "sha256-NeDxBuo1vPvz6tL13Wfu6Nc2ECTdr6dUWDsuPixg5Xs=";
  };

  buildInputs = [ imagemagick exiv2 exiftool ];
  nativeBuildInputs = [ makeWrapper ];

  unpackPhase = ''
    cp $src/exiv2raw.thumbnailer $src/exiv2-thumbnailer.sh .
  '';

  installPhase = ''
    mkdir -p $out/{bin,share/thumbnailers}
    install -m755 exiv2-thumbnailer.sh $out/bin/exiv2-thumbnailer
    install -m644 *.thumbnailer $out/share/thumbnailers
  '';

  postFixup = ''
    sed -ie "s%/usr/local/bin/exiv2-thumbnailer.sh%$out/bin/exiv2-thumbnailer%mg" $out/share/thumbnailers/*

    wrapProgram $out/bin/exiv2-thumbnailer \
      --set PATH ${lib.makeBinPath [
        coreutils
        findutils
        gnused
        which
        exiv2
        imagemagick
        exiftool
      ]}
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Preview RAW files in Nautilus";
    homepage = "https://github.com/emuskardin/nautilus-raw-thumbnails";
    license = lib.licenses.mit;
    mainProgram = "exiv2-thumbnailer";
    platforms = lib.platforms.all;
  };
})
