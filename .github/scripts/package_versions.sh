path="$output_path/$version_name"
file="$output_path/$version_name/readme.txt"
recent="$output_path/recent.md"
is_daily_build=$([[ "$release_tag" == *"daily-autobuild"* ]] && echo "true" || echo "false")

packages=$(jq -r \
  --arg version "$target_version" \
  --arg prefix "$package_prefix" \
  --arg build_type "$build_type" \
  --argjson is_daily_build "$is_daily_build" '
  def ver: split(".") | map(tonumber) | [.[0], (.[1] // 0), (.[2] // 0)];
  ($version | ver) as $v |
  [
    .options.standard[],
    .options.essentials[],
    (if ($build_type == "full" or $build_type == "extended") then .options.full[] else empty end),
    (if $build_type == "extended" then .options.extended[] else empty end)
    | .[]
    | select(
        (.version.min | ver) <= $v and
        (if (.version | has("max")) then $v <= (.version.max | ver) else true end) and
        (if $is_daily_build and has("daily") then (.daily | ascii_downcase) == "true" else true end)
      )
    | $prefix + "-" + .package
  ]
  | unique_by(ascii_downcase)
  | sort_by(ascii_downcase)
  | join(" ")
' ./config/options.json)

echo >> $file
echo >> $file
echo "----------------------------------------" >> $file
echo "External Libraries:">> $file
echo >> $file
for package in $packages; do
  pkg_info=$(pacman -Qi "$package" 2>&1)
  info=$(echo "$pkg_info" | head -n 3)
  if [[ $info == "error"* ]]; then
    continue
  fi
  modified_info="${info/$package_prefix-/}"
  modified_info="${modified_info/ (mingw-w64)/}"
  echo "$modified_info" >> $file
  echo >> $file
  build_date=$(echo "$pkg_info" | grep "Build Date" | cut -d: -f2- | xargs)
  if [[ -n "$build_date" ]]; then
    build_time=$(date -d "$build_date" +%s)
    current_time=$(date +%s)
    diff=$(( current_time - build_time ))
    days_old="2"
    build_date_threshold=$((86400 * $days_old))
    if [[ "$diff" -le "$build_date_threshold" ]]; then
      if [[ ! -f $recent ]]; then
        echo >> $recent
        echo "**Recently Updated External Packages**  " >> $recent
        echo >> $recent
        echo "| package | version |" >> $recent
        echo "| -- | -- |" >> $recent
      fi
      package_name=$(echo "$pkg_info" | grep "^Name" | awk -F: '{print $2}' | xargs)
      package_name="${package_name/$package_prefix-/}"
      package_version=$(echo "$pkg_info" | grep "^Version" | awk -F: '{print $2}' | xargs)
      echo "| $package_name | $package_version |" >> $recent
    fi
  fi
done
