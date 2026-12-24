#!/bin/sh
# Makes an H2 database that Nexus 3.76.1, the last release without Community
# Edition's limits, starts on, out of 3.97.3's, for maintenance.yml's
# nexus-transplant: a copy of a database 3.76.1 made itself, with 3.97.3's rows
# copied into it.
#
# Usage: convert.sh WORK
#
# WORK holds source.mv.db (3.97.3's, copied with Nexus stopped), fresh.mv.db (a
# 3.76.1's, started once on an empty data directory) and h2-new.jar (H2 2.4.240,
# 3.97.3's). It changes source.mv.db, leaves fresh.mv.db as it is, and writes
# converted.mv.db, and report.txt: what was left out.
#
# JAVA_OLD and JAVA_NEW are the commands that run java for each release, each
# seeing WORK at WORK_IN_JAVA (WORK itself where unset). H2_OLD is 3.76.1's own
# H2 jar (2.3.232), as JAVA_OLD sees it.
#
# Rows are copied for every table both databases have, but for those that stay
# 3.76.1's own: its migration history and upgrade tasks, its capabilities and
# scheduled tasks, which are made again, API keys, and usage metrics. Left
# behind besides:
# - the tables and columns 3.76.1 does not have;
# - the rows 3.97.3 marked deleted, which 3.76.1 would serve again;
# - stored passwords and secrets in JSON attributes and the mail settings, and
#   each proxy's upstream login with its password, which 3.97.3 encrypted with
#   a key 3.76.1 cannot be given. They are entered again through Nexus's API.
set -eu

work=$1
j=${WORK_IN_JAVA:-$work}

# run_old DATABASE SCRIPT, run_new DATABASE SCRIPT: H2's RunScript, as Nexus
# opens its database, with no user or password. It stops at the first error.
run_old() {
    $JAVA_OLD -cp "$H2_OLD" org.h2.tools.RunScript -url "jdbc:h2:file:$j/$1" -user "" -password "" -script "$j/$2"
}
run_new() {
    $JAVA_NEW -cp "$j/h2-new.jar" org.h2.tools.RunScript -url "jdbc:h2:file:$j/$1" -user "" -password "" -script "$j/$2"
}

# What holds 3.97.3's data, whatever happens: the dump, the intermediate
# database and the statements.
clean() {
    rm -f "$work/fresh.sql" "$work/fresh-columns.csv" "$work/plan.sql" "$work/source.sql" \
        "$work/copy.sql" "$work/dump.sql" "$work/intermediate.mv.db" "$work/intermediate.trace.db"
}
trap clean EXIT
clean
rm -f "$work/converted.mv.db" "$work/converted.trace.db" "$work/report.txt"

cat > "$work/fresh.sql" <<EOF
CALL CSVWRITE('$j/fresh-columns.csv', 'SELECT TABLE_NAME, COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = ''PUBLIC''');
EOF
cp "$work/fresh.mv.db" "$work/converted.mv.db"
run_old converted fresh.sql

# A JSON member named like a password or secret, with a string value, as Nexus
# picks which attributes to encrypt; and a proxy's whole upstream login, which
# 3.76.1 refuses to start without its password.
secret='"[^"]*(password|secret)[^"]*"\s*:\s*"(\\.|[^"\\])*"\s*,?'
login='"authentication"\s*:\s*\{("(\\.|[^"\\])*"|[^{}"])*"password"\s*:("(\\.|[^"\\])*"|[^{}"])*\}\s*,?'

# The statements are built from what each database holds, as rows of two
# tables in the order they run: TRANSPLANT_SOURCE's change 3.97.3's database,
# and TRANSPLANT_COPY's, written to copy.sql, fill the converted one.
cat > "$work/plan.sql" <<EOF
CREATE TABLE TRANSPLANT_FRESH AS SELECT * FROM CSVREAD('$j/fresh-columns.csv');
CREATE TABLE TRANSPLANT_TABLES AS
SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = 'PUBLIC' AND TABLE_TYPE = 'BASE TABLE'
  AND TABLE_NAME IN (SELECT TABLE_NAME FROM TRANSPLANT_FRESH)
  AND TABLE_NAME NOT IN ('flyway_schema_history', 'UPGRADE_TASKS', 'CAPABILITY_STORAGE_ITEM',
    'API_KEY', 'API_KEY_V2', 'AGGREGATED_METRICS', 'METRICS_LOG', 'ANALYTICS_REPORT',
    'ANALYTICS_REPORT_UPLOAD_RESULT')
  AND TABLE_NAME NOT LIKE 'QRTZ!_%' ESCAPE '!';
CREATE TABLE TRANSPLANT_COLUMNS AS
SELECT c.TABLE_NAME, c.COLUMN_NAME, c.ORDINAL_POSITION, c.DATA_TYPE, c.IDENTITY_BASE
FROM INFORMATION_SCHEMA.COLUMNS c
WHERE c.TABLE_SCHEMA = 'PUBLIC' AND c.TABLE_NAME IN (SELECT TABLE_NAME FROM TRANSPLANT_TABLES)
  AND EXISTS (SELECT 1 FROM TRANSPLANT_FRESH f WHERE f.TABLE_NAME = c.TABLE_NAME AND f.COLUMN_NAME = c.COLUMN_NAME);

CREATE TABLE TRANSPLANT_SOURCE(N INT GENERATED ALWAYS AS IDENTITY, S VARCHAR);
-- Deleted rows: assets, then their components, then repositories.
INSERT INTO TRANSPLANT_SOURCE(S)
SELECT 'DELETE FROM "' || c.TABLE_NAME || '" WHERE DELETED_ON IS NOT NULL;'
FROM INFORMATION_SCHEMA.COLUMNS c
WHERE c.TABLE_SCHEMA = 'PUBLIC' AND c.COLUMN_NAME = 'DELETED_ON'
  AND c.TABLE_NAME IN (SELECT TABLE_NAME FROM TRANSPLANT_TABLES)
ORDER BY CASE WHEN c.TABLE_NAME LIKE '%ASSET' THEN 1 WHEN c.TABLE_NAME LIKE '%COMPONENT' THEN 2 ELSE 3 END,
  c.TABLE_NAME;
-- Each JSON column, a login first, then the members left that are passwords,
-- and the comma each can leave behind.
INSERT INTO TRANSPLANT_SOURCE(S)
SELECT 'UPDATE "' || TABLE_NAME || '" SET "' || COLUMN_NAME || '" = REGEXP_REPLACE(REGEXP_REPLACE(REGEXP_REPLACE(CAST("'
  || COLUMN_NAME || '" AS VARCHAR), ''$login'', '''', ''i''), ''$secret'', '''', ''i''), '',(\s*[}\]])'', ''\$1'') FORMAT JSON WHERE REGEXP_LIKE(CAST("'
  || COLUMN_NAME || '" AS VARCHAR), ''$secret'', ''i'');'
FROM TRANSPLANT_COLUMNS WHERE DATA_TYPE = 'JSON'
ORDER BY TABLE_NAME, COLUMN_NAME;
INSERT INTO TRANSPLANT_SOURCE(S)
SELECT 'UPDATE EMAIL_CONFIGURATION SET PASSWORD = NULL;'
FROM TRANSPLANT_TABLES WHERE TABLE_NAME = 'EMAIL_CONFIGURATION';

CREATE TABLE TRANSPLANT_COPY(N INT GENERATED ALWAYS AS IDENTITY, S VARCHAR);
INSERT INTO TRANSPLANT_COPY(S) VALUES ('CREATE SCHEMA SRC;'), ('SET REFERENTIAL_INTEGRITY FALSE;');
INSERT INTO TRANSPLANT_COPY(S)
SELECT 'CREATE LINKED TABLE SRC."' || TABLE_NAME
  || '"(''org.h2.Driver'', ''jdbc:h2:file:$j/intermediate'', '''', '''', ''PUBLIC'', ''' || TABLE_NAME || ''') READONLY;'
FROM TRANSPLANT_TABLES ORDER BY TABLE_NAME;
INSERT INTO TRANSPLANT_COPY(S)
SELECT 'DELETE FROM PUBLIC."' || TABLE_NAME || '";' FROM TRANSPLANT_TABLES ORDER BY TABLE_NAME;
INSERT INTO TRANSPLANT_COPY(S)
SELECT 'INSERT INTO PUBLIC."' || TABLE_NAME || '"(' || LISTAGG('"' || COLUMN_NAME || '"', ',') WITHIN GROUP (ORDER BY ORDINAL_POSITION)
  || ') SELECT ' || LISTAGG('"' || COLUMN_NAME || '"', ',') WITHIN GROUP (ORDER BY ORDINAL_POSITION)
  || ' FROM SRC."' || TABLE_NAME || '";'
FROM TRANSPLANT_COLUMNS GROUP BY TABLE_NAME ORDER BY TABLE_NAME;
-- Each identity column carries on where 3.97.3's would have.
INSERT INTO TRANSPLANT_COPY(S)
SELECT 'ALTER TABLE PUBLIC."' || TABLE_NAME || '" ALTER COLUMN "' || COLUMN_NAME || '" RESTART WITH ' || IDENTITY_BASE || ';'
FROM TRANSPLANT_COLUMNS WHERE IDENTITY_BASE IS NOT NULL ORDER BY TABLE_NAME, COLUMN_NAME;
INSERT INTO TRANSPLANT_COPY(S) VALUES ('SET REFERENTIAL_INTEGRITY TRUE;'), ('DROP SCHEMA SRC CASCADE;');

CALL CSVWRITE('$j/report.txt', 'SELECT ''table 3.76.1 lacks, with rows: '' || TABLE_NAME || '' '' || ROW_COUNT_ESTIMATE FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = ''PUBLIC'' AND TABLE_TYPE = ''BASE TABLE'' AND TABLE_NAME NOT LIKE ''TRANSPLANT%'' AND TABLE_NAME NOT IN (SELECT TABLE_NAME FROM TRANSPLANT_FRESH) AND ROW_COUNT_ESTIMATE > 0', 'writeColumnHeader=false fieldDelimiter= escape= charset=UTF-8');
CALL CSVWRITE('$j/copy.sql', 'SELECT S FROM TRANSPLANT_COPY ORDER BY N', 'writeColumnHeader=false fieldDelimiter= escape= charset=UTF-8');
CALL CSVWRITE('$j/source.sql', 'SELECT S FROM TRANSPLANT_SOURCE ORDER BY N', 'writeColumnHeader=false fieldDelimiter= escape= charset=UTF-8');
DROP TABLE TRANSPLANT_FRESH;
DROP TABLE TRANSPLANT_TABLES;
DROP TABLE TRANSPLANT_COLUMNS;
DROP TABLE TRANSPLANT_SOURCE;
DROP TABLE TRANSPLANT_COPY;
RUNSCRIPT FROM '$j/source.sql';
SCRIPT NOPASSWORDS NOSETTINGS TO '$j/dump.sql';
EOF
run_new source plan.sql

# Into 3.76.1's H2, whose files 3.97.3's writes in a newer format, then across.
run_old intermediate dump.sql
run_old converted copy.sql
