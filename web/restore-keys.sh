# Replace Dropbear's runtime authorized_keys from the persistent list. Do not append.
K=/etc/persistent/.ssh/authorized_keys
if [ -s "$K" ]; then
 umask 077
 mkdir -p /etc/dropbear
 tmp=$(mktemp /etc/dropbear/.authorized_keys.XXXXXX) || exit 1
 while IFS= read -r key; do
  [ -n "$key" ] || continue
  printf '%s\n' "$key"
 done < "$K" > "$tmp"
 chmod 600 "$tmp"
 mv "$tmp" /etc/dropbear/authorized_keys
fi
