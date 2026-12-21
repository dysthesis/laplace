# Hard links still serialize each file separately in a NAR.
{
  directory,
  maxDepth,
  pattern,
}: ''
  (
    set -o pipefail
    cd "$out/${directory}"
    previous=""
    find . -maxdepth ${toString maxDepth} -path '${pattern}' -type f ! -perm /111 -print0 |
      xargs -0 -r sha256sum -z | LC_ALL=C sort -z |
      while IFS= read -r -d "" entry; do
        hash="''${entry%% *}"
        cursor="''${entry#*  }"
        if [[ $hash == "$previous" ]] && cmp -s "$original" "$cursor"; then
          ln -srfT "$original" "$cursor"
        else
          previous=$hash
          original=$cursor
        fi
      done
  )
''
