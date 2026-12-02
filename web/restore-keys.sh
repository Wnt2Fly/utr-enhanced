# Replace Dropbear's runtime authorized_keys from the persistent list. Do not append.
# Keep native UniFi keys already in the runtime file, then add persistent keys once.
K=/etc/persistent/.ssh/authorized_keys
R=/etc/dropbear/authorized_keys
if [ -s "$K" ]; then
 umask 077
 mkdir -p /etc/dropbear
 tmp=$(mktemp /etc/dropbear/.authorized_keys.XXXXXX) || exit 1
 : > "$tmp"
 if [ -s "$R" ]; then
  while IFS= read -r key; do
   [ -n "$key" ] || continue
   grep -Fqx "$key" "$tmp" || printf '%s\n' "$key" >> "$tmp"
  done < "$R"
 fi
 while IFS= read -r key; do
  [ -n "$key" ] || continue
  grep -Fqx "$key" "$tmp" || printf '%s\n' "$key" >> "$tmp"
 done < "$K"
 chmod 600 "$tmp"
 mv "$tmp" /etc/dropbear/authorized_keys
fi
