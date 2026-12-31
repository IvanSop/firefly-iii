#!/usr/bin/env bash
set -e

cd "${FIREFLY_III_PATH:-/var/www/html}"
export IS_DOCKER=true

info() {
    echo "  [i] $1"
}

# Allow secrets to be supplied through *_FILE environment variables.
file_env() {
    local var="$1"
    local fileVar="${var}_FILE"
    if [ -n "${!var:-}" ] && [ -n "${!fileVar:-}" ]; then
        echo "error: both $var and $fileVar are set (but are exclusive)" >&2
        exit 1
    fi
    if [ -z "${!var:-}" ] && [ -n "${!fileVar:-}" ]; then
        local value
        value="$(< "${!fileVar}")"
        export "$var=$value"
    fi
}

envs=(
    APP_KEY DB_CONNECTION DB_HOST DB_PORT DB_DATABASE DB_USERNAME DB_PASSWORD
    MAIL_MAILER MAIL_HOST MAIL_PORT MAIL_FROM MAIL_USERNAME MAIL_PASSWORD
    STATIC_CRON_TOKEN PASSPORT_PRIVATE_KEY PASSPORT_PUBLIC_KEY
)
for e in "${envs[@]}"; do
    file_env "$e"
done

case "${APP_KEY:-}" in
    ""|"SomeRandomStringOf32CharsExactly"|"base64:U29tZVJhbmRvbVN0cmluZ09mMzJDaGFyc0V4YWN0bHk=")
        echo "APP_KEY is missing or still the public example value. Set APP_KEY to a random string of exactly 32 characters." >&2
        exit 1
        ;;
esac

dbConnection="${DB_CONNECTION:-mysql}"

if [ "$dbConnection" = "sqlite" ]; then
    touch storage/database/database.sqlite
    info "Touched database.sqlite for SQLite"
else
    dbPort="${DB_PORT:-}"
    if [ -z "$dbPort" ]; then
        if [ "$dbConnection" = "pgsql" ]; then
            dbPort=5432
        else
            dbPort=3306
        fi
    fi
    if [ -n "${DB_HOST:-}" ]; then
        info "Waiting for the database at ${DB_HOST}:${dbPort}..."
        /usr/local/bin/wait-for-it.sh "${DB_HOST}:${dbPort}" -t 60 -- echo "  [i] Database is up."
    fi
fi

info "Running database setup..."
php artisan firefly-iii:create-database
php artisan firefly-iii:upgrade-database
php artisan firefly-iii:laravel-passport-keys
chmod 600 storage/oauth-public.key storage/oauth-private.key 2>/dev/null || true
php artisan firefly-iii:set-latest-version --james-is-cool || true

info "Refreshing caches..."
php artisan event:clear >/dev/null 2>&1 || true
php artisan cache:clear >/dev/null 2>&1 || true
php artisan config:cache
php artisan event:cache
php artisan route:cache

php artisan firefly-iii:verify-security-alerts || true
php artisan firefly-iii:instructions install || true

info "Firefly III is ready."
