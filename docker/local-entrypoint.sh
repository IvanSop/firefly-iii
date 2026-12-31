#!/bin/sh
set -e

cd /var/www/html

echo "Waiting for database at ${DB_HOST}:${DB_PORT}..."
attempt=0
until php -r '
    try {
        new PDO(
            "mysql:host=".getenv("DB_HOST").";port=".(getenv("DB_PORT") ?: "3306").";dbname=".getenv("DB_DATABASE"),
            getenv("DB_USERNAME"),
            getenv("DB_PASSWORD")
        );
    } catch (Throwable $e) {
        fwrite(STDERR, $e->getMessage().PHP_EOL);
        exit(1);
    }
'; do
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 60 ]; then
        echo "Database did not become ready in time." >&2
        exit 1
    fi
    sleep 2
done

echo "Running database upgrade..."
php artisan firefly-iii:upgrade-database
php artisan firefly-iii:laravel-passport-keys
php artisan firefly-iii:instructions install || true

echo "Starting Firefly III on http://0.0.0.0:8080 ..."
exec php artisan serve --host=0.0.0.0 --port=8080
