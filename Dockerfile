# Copy WordPress entrypoint files from official image
ARG PHP_VERSION=8.4
ARG WORDPRESS_PHP_VERSION=${PHP_VERSION}
FROM wordpress:php${WORDPRESS_PHP_VERSION}-apache AS wordpress-official

# WordPress core, brought up to WORDPRESS_VERSION when the official image is older.
# The official image stops getting WordPress updates when docker-library drops a
# PHP line (php7.4 froze at 6.1.1), so CI passes the newest release WordPress
# offers for this PHP line. Empty WORDPRESS_VERSION keeps the official image's core.
FROM wordpress-official AS wordpress-core
ARG WORDPRESS_VERSION=
COPY .docker/quant/scripts/wordpress-core-update.sh /usr/local/bin/wordpress-core-update.sh
RUN sh /usr/local/bin/wordpress-core-update.sh "${WORDPRESS_VERSION}" /usr/src/wordpress

# Use our secure app-apache-php base image instead of vulnerable WordPress base
FROM ghcr.io/quantcdn-templates/app-apache-php:${PHP_VERSION}

# Always remove the default content provided by the base image.
RUN rm -rf /var/www/html/* /var/www/html/.*  2>/dev/null || true

# Install LDAP support for PHP
RUN apt-get update && apt-get install -y \
    libldap2-dev \
    && docker-php-ext-configure ldap \
    && docker-php-ext-install ldap \
    && rm -rf /var/lib/apt/lists/*

# Copy WordPress source files (official image, brought up to WORDPRESS_VERSION)
COPY --from=wordpress-core --chown=www-data:www-data /usr/src/wordpress /usr/src/wordpress
# Copy pre-created wp-content structure from official image  
COPY --from=wordpress-official --chown=www-data:www-data /var/www/html/wp-content /var/www/html/wp-content

# Install WP-CLI (system packages and PHP extensions already handled by base image)
RUN curl -O https://raw.githubusercontent.com/wp-cli/wp-cli/v2.11.0/utils/wp-completion.bash \
    && curl -L https://github.com/wp-cli/wp-cli/releases/download/v2.11.0/wp-cli-2.11.0.phar -o /usr/local/bin/wp-cli.phar \
    && chmod +x /usr/local/bin/wp-cli.phar

# Copy WP-CLI wrapper script that sources environment mapping directly
COPY .docker/quant/scripts/wp-cli-wrapper.sh /usr/local/bin/wp
RUN chmod +x /usr/local/bin/wp

# Include repository mu-plugins (synced into wp-content at runtime)
COPY mu-plugins/ /mu-plugins/

# Include Quant config include (synced into site root at runtime)
COPY .docker/quant/quant-include.php /quant/

# Copy custom entrypoint scripts to Quant platform location (if any exist)
COPY .docker/quant/entrypoints/ /quant-entrypoint.d/
RUN if [ "$(ls -A /quant-entrypoint.d/)" ]; then chmod +x /quant-entrypoint.d/*; fi

# Copy custom PHP configuration files (if any exist)
COPY .docker/quant/php.ini.d/ /usr/local/etc/php/conf.d/

# WordPress-specific OPcache exclusions (runtime-generated PHP: Wordfence
# wflogs, cache dirs). Overwrites the base image's empty blacklist.
COPY .docker/quant/opcache-blacklist.txt /usr/local/etc/php/opcache-blacklist.txt

# Create volume mount point (mirroring official WordPress image)
VOLUME /var/www/html

# Copy WordPress files from official image
COPY --from=wordpress-official --chown=www-data:www-data /usr/src/wordpress/wp-config-docker.php /usr/src/wordpress/
COPY --from=wordpress-official /usr/local/bin/docker-entrypoint.sh /usr/local/bin/

# Copy Quant scripts
COPY .docker/quant/scripts/quant-post-wordpress-setup.sh /usr/local/bin/
COPY --chmod=755 .docker/quant/scripts/quant-wflogs-seed /usr/local/bin/
COPY .docker/quant/scripts/apache2-foreground-wrapper.sh /usr/local/bin/
COPY .docker/quant/scripts/docker-entrypoint-wrapper.sh /usr/local/bin/
RUN chmod +x /usr/local/bin/quant-post-wordpress-setup.sh /usr/local/bin/apache2-foreground-wrapper.sh /usr/local/bin/docker-entrypoint-wrapper.sh

# Create docker-ensure-installed.sh symlink (https://github.com/docker-library/wordpress/issues/969)
RUN ln -svfT docker-entrypoint.sh /usr/local/bin/docker-ensure-installed.sh

# Copy custom entrypoint for local development that runs /quant-entrypoint.d/ scripts
COPY .docker/docker-entrypoint.sh /usr/local/bin/docker-entrypoint-wordpress.sh
RUN chmod +x /usr/local/bin/docker-entrypoint-wordpress.sh

# Clear document root so WordPress entrypoint can detect empty directory
RUN rm -rf /var/www/html/* /var/www/html/.*  2>/dev/null || true

# Use Wrapper (env mapping) -> WordPress entrypoint -> Custom Quant setup -> Apache
# In Quant Cloud, platform wrapper runs /quant-entrypoint.d/ scripts
# For local dev, copy docker-compose.override.yml.example to docker-compose.override.yml
ENTRYPOINT ["docker-entrypoint-wrapper.sh"]
CMD ["apache2-foreground-wrapper.sh"] 
