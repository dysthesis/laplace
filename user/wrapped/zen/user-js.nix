# arkenfox 140.0 plus local overrides, applied through autoconfig
# (mozilla.cfg). pref() there sets user values on every start, like user.js.
{
  fetchurl,
  runCommand,
}: let
  arkenfox = fetchurl {
    url = "https://raw.githubusercontent.com/arkenfox/user.js/9103afafff2b5287b495c1a1268968fdb447d66f/user.js";
    hash = "sha256-/cz0dnQXKa3c/DqUTAEwBV0I9Tc3x6uzU6rtYijg3Zo=";
  };
in
  runCommand "zen-arkenfox.cfg" {} ''
    echo 'var user_pref = pref;' > $out
    cat ${arkenfox} ${./user-overrides.js} >> $out
  ''
