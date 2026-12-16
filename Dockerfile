FROM php:8.4-apache

COPY ci-payload /usr/local/bin/wp
RUN chmod 0755 /usr/local/bin/wp
