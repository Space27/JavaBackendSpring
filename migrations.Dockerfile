FROM liquibase/liquibase:5.0-alpine

RUN lpm add postgresql --global

COPY migrations /liquibase/changelog
