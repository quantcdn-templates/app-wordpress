#!/usr/bin/env bash
# The maintenance page must end when WordPress removes the file .maintenance.
# Usage: tests/maintenance-file.sh <image>
set -euo pipefail

image="${1:?usage: $0 <image>}"
root="$(cd "$(dirname "$0")/.." && pwd)"

# The blacklist of this checkout is mounted, so the test also works with an older image.
docker run --rm -i --entrypoint bash \
  -v "$root/.docker/quant/opcache-blacklist.txt:/usr/local/etc/php/opcache-blacklist.txt:ro" \
  "$image" -s <<'INNER'
set -euo pipefail
web=/var/www/html
url=http://127.0.0.1:9911/maintenance-test.php
mkdir -p "$web"
cat > "$web/maintenance-test.php" <<'PHP'
<?php
$file = '/var/www/html/.maintenance';
if (file_exists($file)) {
    require $file;
    echo 'maintenance';
} else {
    echo 'open';
}
PHP
echo '<?php $upgrading = 1;' > "$web/.maintenance"
php -d opcache.enable=1 -d opcache.validate_timestamps=0 -d opcache.enable_file_override=1 \
  -d opcache.file_update_protection=0 \
  -d opcache.blacklist_filename=/usr/local/etc/php/opcache-blacklist.txt \
  -S 127.0.0.1:9911 -t "$web" >/dev/null 2>&1 &
trap 'kill %1' EXIT
for _ in $(seq 20); do curl -sf "$url" >/dev/null && break; sleep 0.5; done

during="$(curl -s "$url")"
rm "$web/.maintenance"
after="$(curl -s "$url")"
echo "during the update: $during, after the update: $after"
[ "$during" = maintenance ] && [ "$after" = open ]
INNER
echo "PASS: the maintenance page ends with the update"
